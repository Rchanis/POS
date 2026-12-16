using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 30: Devolución total o parcial, por línea y Cantidad, con Autorización del Dueño.</summary>
public class DevolucionPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Tubo, Guid Turno, Guid Venta)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";
    }

    /// <summary>10 m de tubo a Q5; la Venta C1-0001 lleva 4 m por Q48 (pagados con tarjeta) y la Caja sigue con su Turno abierto.</summary>
    private static async Task<Escenario> ConVenta(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m });
        await dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = tubo.Id, unidad = "m", cantidad = 10m, costo = 5m } } });
        var turno = Guid.NewGuid();
        var venta = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(venta, "C1-0001", turno, 48m, productoId: tubo.Id, cantidad: 4m, unidad: "m", pagos: [Pago("Tarjeta", 48m)]));
        return new Escenario(api, negocio, dueno, caja, tubo.Id, turno, venta);
    }

    private static Task<HttpResponseMessage> Devolver(HttpClient quien, Escenario e, decimal cantidad, string destino = "existencias",
        string metodo = "Tarjeta", Guid? autorizadoPor = null) =>
        quien.PostAsJsonAsync($"{e.N}/ventas/{e.Venta}/devoluciones", new
        {
            turnoId = e.Turno,
            metodo,
            autorizadoPor = autorizadoPor ?? e.Negocio.Sembrado.DuenoId,
            lineas = new[] { new { indice = 0, cantidad, destino } },
        });

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_devolucion_parcial_se_valua_al_precio_cobrado_y_regresa_a_existencias_sin_tocar_el_costo(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        await e.Dueno.PostAsJsonAsync($"{e.N}/entradas", new { lineas = new[] { new { productoId = e.Tubo, unidad = "m", cantidad = 4m, costo = 8m } } });

        var respuesta = await Devolver(e.Dueno, e, 1.5m);

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var devolucion = await respuesta.Content.ReadFromJsonAsync<DevolucionVista>();
        Assert.Equal(18m, devolucion!.Monto);
        Assert.Equal("Tarjeta", devolucion.Metodo);
        Assert.Equal("C1-0001", devolucion.VentaNumero);
        var producto = (await e.Dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"{e.N}/productos"))!.Single();
        Assert.Equal(11.5m, producto.Existencias);
        Assert.Equal(6.2m, producto.Costo);
        var historial = await e.Dueno.GetFromJsonAsync<List<MovimientoDeInventario>>($"{e.N}/productos/{e.Tubo}/historial");
        Assert.Equal("devolucion", historial![0].Tipo);
        Assert.Equal(5m, historial[0].Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task No_se_devuelve_mas_de_lo_vendido_menos_lo_ya_devuelto(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;

        var primera = await Devolver(e.Dueno, e, 3m);
        var demasiado = await Devolver(e.Dueno, e, 1.5m);
        var loQueQueda = await Devolver(e.Dueno, e, 1m);

        Assert.Equal(HttpStatusCode.OK, primera.StatusCode);
        Assert.Equal("cantidad_invalida", (await demasiado.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
        Assert.Equal(HttpStatusCode.OK, loQueQueda.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task A_perdida_no_regresa_a_existencias(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;

        var respuesta = await Devolver(e.Dueno, e, 1m, destino: "merma");

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        Assert.Equal(6m, (await e.Dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"{e.N}/productos"))!.Single().Existencias);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dinero_sale_por_el_mismo_metodo_o_en_efectivo_y_queda_en_el_turno_abierto(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;

        var otroMetodo = await Devolver(e.Dueno, e, 1m, metodo: "Transferencia");
        var enEfectivo = await Devolver(e.Dueno, e, 1m, metodo: "Efectivo");

        Assert.Equal("metodo_invalido", (await otroMetodo.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
        Assert.Equal(HttpStatusCode.OK, enEfectivo.StatusCode);
        var turnos = await e.Dueno.GetFromJsonAsync<List<TurnoConDevoluciones>>($"{e.N}/turnos");
        Assert.Equal(12m, turnos!.Single().Devoluciones.Single().Monto);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Con_el_turno_cerrado_o_sin_autorizacion_no_se_devuelve(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        var sinDueno = await Devolver(luis, e, 1m, autorizadoPor: Guid.NewGuid());
        await e.Caja.Subir(e.Negocio, OperacionesDeTurno.Corte(e.Turno, 0m, 0m, 0m));
        var turnoCerrado = await Devolver(luis, e, 1m);

        Assert.Equal(HttpStatusCode.Forbidden, sinDueno.StatusCode);
        Assert.Equal("turno_cerrado", (await turnoCerrado.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
    }
}

public sealed record LineaDevueltaVista(int Indice, string Descripcion, decimal Cantidad, string Unidad, decimal Monto, string Destino);

public sealed record DevolucionVista(Guid Id, Guid VentaId, string VentaNumero, decimal Monto, string Metodo, List<LineaDevueltaVista> Lineas);

public sealed record TurnoConDevoluciones(Guid Id, List<DevolucionVista> Devoluciones);
