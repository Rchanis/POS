using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 31: anular o devolver una Venta con Fiado resta primero lo fiado del Saldo.</summary>
public class DevolucionFiadaPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Rosa, Guid Turno, Guid Venta)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";
    }

    /// <summary>Doña Rosa debía Q20; la Venta C1-0001 de 4 m de tubo (Q100) fue Q40 en efectivo y Q60 al Fiado: debe Q80.</summary>
    private static async Task<Escenario> VentaMixta(string @base, bool puedeFiar = true)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = (await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });
        var turno = Guid.NewGuid();
        var venta = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0000", turno, 20m, clienteId: rosa, pagos: [Pago("Fiado", 20m)]),
            Operaciones.Venta(venta, "C1-0001", turno, 100m, cantidad: 4m, clienteId: rosa, pagos: [Pago("Efectivo", 40m), Pago("Fiado", 60m)]));
        if (!puedeFiar) await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = false });
        return new Escenario(api, negocio, dueno, caja, rosa, turno, venta);
    }

    private static Task<HttpResponseMessage> Devolver(Escenario e, decimal cantidad, string metodo = "Efectivo", bool aSaldoAFavor = false) =>
        e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{e.Venta}/devoluciones", new
        {
            turnoId = e.Turno, metodo, autorizadoPor = e.Negocio.Sembrado.DuenoId, aSaldoAFavor,
            lineas = new[] { new { indice = 0, cantidad, destino = "existencias" } },
        });

    private static async Task<decimal> Saldo(Escenario e) =>
        (await e.Dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"{e.N}/clientes"))!.Single().Saldo;

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_devolucion_resta_primero_lo_fiado_y_el_resto_sale_en_dinero(string @base)
    {
        var e = await VentaMixta(@base);
        await using var _ = e.Api;

        var primera = await (await Devolver(e, 2m)).Content.ReadFromJsonAsync<DevolucionFiada>();
        var segunda = await (await Devolver(e, 2m)).Content.ReadFromJsonAsync<DevolucionFiada>();

        Assert.Equal((50m, 50m, 0m, 30m), (primera!.Monto, primera.ACuenta, primera.Dinero, primera.SaldoNuevo!.Value));
        Assert.Equal((50m, 10m, 40m, 20m), (segunda!.Monto, segunda.ACuenta, segunda.Dinero, segunda.SaldoNuevo!.Value));
        Assert.Equal(20m, await Saldo(e));
        var cuenta = await e.Dueno.GetFromJsonAsync<List<MovimientoDeCuentaVista>>($"{e.N}/clientes/{e.Rosa}/cuenta");
        Assert.Equal(["fiado", "fiado", "devolucion", "devolucion"], cuenta!.Select(m => m.Tipo));
        Assert.Equal("C1-0001", cuenta![^1].Numero);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Lo_que_sobra_puede_quedar_como_saldo_a_favor_si_el_cliente_puede_fiar(string @base)
    {
        var e = await VentaMixta(@base);
        await using var _ = e.Api;

        var devolucion = await (await Devolver(e, 4m, aSaldoAFavor: true)).Content.ReadFromJsonAsync<DevolucionFiada>();

        Assert.Equal((100m, 0m, -20m), (devolucion!.ACuenta, devolucion.Dinero, devolucion.SaldoNuevo!.Value));
        Assert.Equal(-20m, await Saldo(e));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Sin_puede_fiar_lo_que_sobra_no_queda_como_saldo_a_favor(string @base)
    {
        var e = await VentaMixta(@base, puedeFiar: false);
        await using var _ = e.Api;

        var respuesta = await Devolver(e, 4m, aSaldoAFavor: true);

        Assert.Equal("sin_puede_fiar", (await respuesta.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Anular_una_venta_fiada_resta_lo_fiado_del_saldo_con_un_movimiento_visible(string @base)
    {
        var e = await VentaMixta(@base);
        await using var _ = e.Api;

        var respuesta = await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{e.Venta}/anular", new { motivo = "Error", autorizadoPor = e.Negocio.Sembrado.DuenoId });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        Assert.Equal(20m, await Saldo(e));
        var cuenta = await e.Dueno.GetFromJsonAsync<List<MovimientoDeCuentaVista>>($"{e.N}/clientes/{e.Rosa}/cuenta");
        Assert.Equal(("anulacion", -60m, 20m), (cuenta![^1].Tipo, cuenta[^1].Monto, cuenta[^1].SaldoDespues));
    }
}

public sealed record DevolucionFiada(decimal Monto, decimal ACuenta, decimal Dinero, decimal? SaldoNuevo);
