using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Tickets 39 y 40: "Para facturar" y los pendientes de FEL al anular o devolver una Venta facturada.</summary>
public class ParaFacturarPruebas
{
    private static readonly object Nit = new { tipo = "NIT", documento = "1234567", nombre = "Ferretería El Clavo" };

    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Turno)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";

        public async Task<Guid> Vender(string numero, decimal total, string fecha, string regimen = "General", object? receptor = null)
        {
            var id = Guid.NewGuid();
            await Caja.Subir(Negocio, Operaciones.Venta(id, numero, Turno, total, fechaHora: fecha, regimen: regimen, receptor: receptor));
            return id;
        }

        public Task<ParaFacturar?> Lista() => Dueno.GetFromJsonAsync<ParaFacturar>($"{N}/para-facturar");
    }

    private static async Task<Escenario> Armar(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-20T10:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m, "2026-12-08T08:00:00-06:00"));
        return new Escenario(api, negocio, dueno, caja, turno);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task En_regimen_general_lista_las_ventas_pendientes_por_dia_con_su_desglose(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Vender("C1-0001", 112m, "2026-12-15T09:30:00-06:00");
        await e.Vender("C1-0002", 56m, "2026-12-15T20:30:00-06:00");
        await e.Vender("C1-0003", 22.40m, "2026-12-16T09:00:00-06:00");

        var lista = await e.Lista();

        Assert.Equal(["2026-12-16", "2026-12-15"], lista!.Dias.Select(d => d.Fecha));
        var dia15 = lista.Dias[1];
        Assert.Equal(["C1-0001", "C1-0002"], dia15.Ventas.Select(v => v.Numero));
        Assert.Equal((168m, 150m, 18m), (dia15.Total, dia15.Gravable, dia15.Iva));
        Assert.Null(dia15.FacturaDiaria);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task En_pequeno_contribuyente_las_menores_de_50_van_en_la_factura_diaria_y_aparte_las_demas(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        const string pc = "PequenoContribuyente";
        await e.Vender("C1-0001", 20m, "2026-12-15T09:30:00-06:00", pc);
        await e.Vender("C1-0002", 15m, "2026-12-15T10:30:00-06:00", pc);
        await e.Vender("C1-0003", 80m, "2026-12-15T11:30:00-06:00", pc);
        await e.Vender("C1-0004", 10m, "2026-12-15T12:30:00-06:00", pc, Nit);

        var dia = (await e.Lista())!.Dias.Single();

        Assert.Equal((35m, 2), (dia.FacturaDiaria!.Total, dia.FacturaDiaria.Cantidad));
        Assert.Equal(["C1-0003", "C1-0004"], dia.Ventas.Select(v => v.Numero));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Marcar_facturada_la_saca_de_la_lista_con_su_numero_de_fel(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var venta = await e.Vender("C1-0001", 112m, "2026-12-15T09:30:00-06:00");
        await e.Vender("C1-0002", 20m, "2026-12-15T09:40:00-06:00", "PequenoContribuyente");
        await e.Vender("C1-0003", 30m, "2026-12-15T09:50:00-06:00", "PequenoContribuyente");

        var marcar = await e.Dueno.PostAsJsonAsync($"{e.N}/para-facturar/ventas/{venta}/facturada", new { numeroFel = "A1B2-3344" });
        var diaria = await e.Dueno.PostAsJsonAsync($"{e.N}/para-facturar/diaria/2026-12-15/facturada", new { numeroFel = (string?)null });

        Assert.Equal(HttpStatusCode.NoContent, marcar.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, diaria.StatusCode);
        Assert.Empty((await e.Lista())!.Dias);
        var guardada = await e.Dueno.GetFromJsonAsync<VentaConFel>($"{e.N}/ventas/{venta}");
        Assert.Equal(("facturada", "A1B2-3344"), (guardada!.Fel.Estado, guardada.Fel.Numero));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Destaca_lo_que_lleva_mas_tiempo_segun_el_plazo_de_10_dias(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Vender("C1-0001", 112m, "2026-12-08T09:30:00-06:00");
        await e.Vender("C1-0002", 112m, "2026-12-19T09:30:00-06:00");

        var lista = await e.Lista();

        Assert.Equal(10, lista!.PlazoDias);
        Assert.Equal([(1, false), (12, true)], lista.Dias.Select(d => (d.DiasPendiente, d.Vencido)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_ve_para_facturar(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"{e.N}/para-facturar")).StatusCode);
    }

    private static Task<HttpResponseMessage> Anular(Escenario e, Guid venta) =>
        e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{venta}/anular", new { motivo = "Error", autorizadoPor = e.Negocio.Sembrado.DuenoId });

    private static Task<HttpResponseMessage> Devolver(Escenario e, Guid venta) =>
        e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{venta}/devoluciones", new
        {
            turnoId = e.Turno, metodo = "Efectivo", autorizadoPor = e.Negocio.Sembrado.DuenoId,
            lineas = new[] { new { indice = 0, cantidad = 1m, destino = "merma" } },
        });

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Anular_o_devolver_una_venta_facturada_deja_el_pendiente_de_fel_y_el_dueno_lo_marca_hecho(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var anulada = await e.Vender("C1-0001", 112m, "2026-12-15T09:30:00-06:00");
        var devuelta = await e.Vender("C1-0002", 56m, "2026-12-15T09:40:00-06:00");
        var sinFacturar = await e.Vender("C1-0003", 56m, "2026-12-15T09:50:00-06:00");
        await e.Dueno.PostAsJsonAsync($"{e.N}/para-facturar/ventas/{anulada}/facturada", new { numeroFel = "F-1" });
        await e.Dueno.PostAsJsonAsync($"{e.N}/para-facturar/ventas/{devuelta}/facturada", new { numeroFel = "F-2" });

        var respuestaAnular = await (await Anular(e, anulada)).Content.ReadFromJsonAsync<VentaConPendientes>();
        var respuestaDevolver = await (await Devolver(e, devuelta)).Content.ReadFromJsonAsync<ConPendienteFel>();
        await Anular(e, sinFacturar);
        var pendientes = (await e.Lista())!.PendientesFel;

        Assert.Equal("anularFel", respuestaAnular!.PendientesFel.Single().Tipo);
        Assert.Equal("notaCredito", respuestaDevolver!.PendienteFel);
        Assert.Equal([("C1-0001", "anularFel", "F-1"), ("C1-0002", "notaCredito", "F-2")],
            pendientes.Select(p => (p.VentaNumero, p.Tipo, p.NumeroFel)).OrderBy(p => p.VentaNumero));

        var hecho = await e.Dueno.PostAsync($"{e.N}/para-facturar/pendientes/{pendientes[0].Id}/hecho", null);

        Assert.Equal(HttpStatusCode.NoContent, hecho.StatusCode);
        Assert.Single((await e.Lista())!.PendientesFel);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Si_estaba_en_una_factura_diaria_avisa_que_hay_que_corregirla(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var venta = await e.Vender("C1-0001", 20m, "2026-12-15T09:30:00-06:00", "PequenoContribuyente");
        await e.Dueno.PostAsJsonAsync($"{e.N}/para-facturar/diaria/2026-12-15/facturada", new { numeroFel = "D-15" });

        var respuesta = await (await Anular(e, venta)).Content.ReadFromJsonAsync<VentaConPendientes>();

        Assert.Equal("corregirFacturaDiaria", respuesta!.PendientesFel.Single().Tipo);
        var pendiente = (await e.Lista())!.PendientesFel.Single();
        Assert.Equal(("corregirFacturaDiaria", "D-15"), (pendiente.Tipo, pendiente.NumeroFel));
    }
}

public sealed record VentaParaFacturar(Guid Id, string Numero, decimal Total, decimal? Gravable, decimal? Iva);

public sealed record FacturaDiariaPendiente(decimal Total, int Cantidad);

public sealed record DiaParaFacturar(
    string Fecha, int DiasPendiente, bool Vencido, List<VentaParaFacturar> Ventas, decimal Total, decimal Gravable, decimal Iva,
    FacturaDiariaPendiente? FacturaDiaria);

public sealed record PendienteDeFel(Guid Id, string VentaNumero, string Tipo, string? NumeroFel);

public sealed record ParaFacturar(int PlazoDias, List<DiaParaFacturar> Dias, List<PendienteDeFel> PendientesFel);

public sealed record FelDeVenta(string? Estado, string? Numero);

public sealed record VentaConFel(FelDeVenta Fel);

public sealed record ConPendienteFel(string? PendienteFel);

public sealed record PendienteEnVenta(string Tipo);

public sealed record VentaConPendientes(List<PendienteEnVenta> PendientesFel);
