using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Tickets 41 y 42: Reportes del Dueño (Resumen de ventas, Más vendidos, Ganancia) con periodo, filtros y Excel.</summary>
public class ReportesPruebas
{
    private static object Pago(string metodo, decimal monto) => new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Turno, Guid Rosa)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";

        public Task<ResumenDeVentas?> Resumen(string consulta = "desde=2026-12-15&hasta=2026-12-15") =>
            Dueno.GetFromJsonAsync<ResumenDeVentas>($"{N}/reportes/resumen?{consulta}");
    }

    private static async Task<Escenario> Armar(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = (await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));
        return new Escenario(api, negocio, dueno, caja, turno, rosa);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_resumen_suma_ventas_resta_devoluciones_y_aparte_lo_cobrado_de_fiados(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var conDevolucion = Guid.NewGuid();
        var anulada = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio,
            Operaciones.Venta(conDevolucion, "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00", cantidad: 2, precio: 50m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 50m, "2026-12-15T10:00:00-06:00", pagos: [Pago("Tarjeta", 50m)]),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", e.Turno, 30m, "2026-12-15T11:00:00-06:00", clienteId: e.Rosa, pagos: [Pago("Fiado", 30m)]),
            Operaciones.Venta(anulada, "C1-0004", e.Turno, 70m, "2026-12-15T12:00:00-06:00"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0005", e.Turno, 999m, "2026-12-16T09:00:00-06:00"),
            new
            {
                id = Guid.NewGuid(), tipo = "abono",
                datos = new { id = Guid.NewGuid(), turnoId = e.Turno, clienteId = e.Rosa, monto = 20m, metodo = "Efectivo", numero = "C1-0006", fechaHora = "2026-12-15T13:00:00-06:00" },
            });
        var duenoId = e.Negocio.Sembrado.DuenoId;
        await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{anulada}/anular", new { motivo = "Error", autorizadoPor = duenoId });
        await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{conDevolucion}/devoluciones", new
        {
            turnoId = e.Turno, metodo = "Efectivo", autorizadoPor = duenoId, lineas = new[] { new { indice = 0, cantidad = 1m, destino = "existencias" } },
        });

        var resumen = await e.Resumen();

        Assert.Equal((180m, 50m, 130m, 3), (resumen!.Ventas, resumen.Devoluciones, resumen.VentasNetas, resumen.NumeroDeVentas));
        Assert.Equal([("Efectivo", 100m), ("Fiado", 30m), ("Tarjeta", 50m)], resumen.PorMetodo.Select(m => (m.Metodo, m.Total)).OrderBy(m => m.Metodo));
        Assert.Equal(20m, resumen.CobradoDeFiados);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Se_filtra_por_caja_y_por_cajero(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var luis = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio,
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00", usuarioId: luis),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 40m, "2026-12-15T10:00:00-06:00"));

        var deLuis = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&usuarioId={luis}");
        var deLaCaja = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&cajaId={e.Negocio.Caja.Id}");
        var deOtraCaja = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&cajaId={Guid.NewGuid()}");

        Assert.Equal(100m, deLuis!.Ventas);
        Assert.Equal(140m, deLaCaja!.Ventas);
        Assert.Equal(0m, deOtraCaja!.Ventas);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Avisa_que_caja_tiene_ventas_sin_subir(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.GetAsync($"{e.N}/caja/bajada?marca=0&pendientes=3");

        var resumen = await e.Resumen();

        var aviso = resumen!.SinSincronizar.Single();
        Assert.Equal((e.Negocio.Caja.Nombre, 3), (aviso.Caja, aviso.Pendientes));
        Assert.Equal(DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"), aviso.UltimaSincronizacion);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_caja_con_turno_abierto_que_no_sincroniza_hace_rato_tambien_avisa(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.GetAsync($"{e.N}/caja/bajada?marca=0&pendientes=0");
        var alDia = await e.Resumen();
        e.Api.Reloj.Adelantar(TimeSpan.FromMinutes(30));

        var atrasada = await e.Resumen();

        Assert.Empty(alDia!.SinSincronizar);
        Assert.Single(atrasada!.SinSincronizar);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_resumen_se_descarga_en_excel(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.Subir(e.Negocio, Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00"));

        var respuesta = await e.Dueno.GetAsync($"{e.N}/reportes/resumen?desde=2026-12-15&hasta=2026-12-15&formato=xlsx");

        Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", respuesta.Content.Headers.ContentType?.MediaType);
        Assert.Contains("Ventas netas", await TextoDeLaHoja(respuesta));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_ve_reportes(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"{e.N}/reportes/resumen?desde=2026-12-15&hasta=2026-12-15")).StatusCode);
    }

    public static async Task<string> TextoDeLaHoja(HttpResponseMessage respuesta)
    {
        using var zip = new ZipArchive(new MemoryStream(await respuesta.Content.ReadAsByteArrayAsync()));
        using var lector = new StreamReader(zip.GetEntry("xl/worksheets/sheet1.xml")!.Open());
        return await lector.ReadToEndAsync();
    }
}

public sealed record TotalPorMetodo(string Metodo, decimal Total);

public sealed record CajaSinSincronizar(Guid CajaId, string Caja, DateTimeOffset? UltimaSincronizacion, int Pendientes);

public sealed record ResumenDeVentas(
    decimal Ventas, decimal Devoluciones, decimal VentasNetas, int NumeroDeVentas, List<TotalPorMetodo> PorMetodo, decimal CobradoDeFiados,
    List<CajaSinSincronizar> SinSincronizar);
