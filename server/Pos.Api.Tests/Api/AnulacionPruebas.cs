using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 29: Anulación de Venta con Autorización del Dueño, mientras su Turno siga abierto.</summary>
public class AnulacionPruebas
{
    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Tubo, Guid Turno, Guid Venta)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";
    }

    /// <summary>10 m de tubo a Q5 de Costo; se venden 4 m en la Venta C1-0001.</summary>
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
            Operaciones.Venta(venta, "C1-0001", turno, 48m, productoId: tubo.Id, cantidad: 4m, unidad: "m"));
        return new Escenario(api, negocio, dueno, caja, tubo.Id, turno, venta);
    }

    private static Task<HttpResponseMessage> Anular(HttpClient quien, Escenario e, string? motivo = "Se equivocó de producto", Guid? autorizadoPor = null) =>
        quien.PostAsJsonAsync($"{e.N}/ventas/{e.Venta}/anular", new { motivo, autorizadoPor = autorizadoPor ?? e.Negocio.Sembrado.DuenoId });

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Anular_deja_la_venta_anulada_con_quien_pidio_y_quien_autorizo_y_todo_regresa_a_existencias(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        var respuesta = await Anular(luis, e);

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var venta = await e.Dueno.GetFromJsonAsync<VentaAnulada>($"{e.N}/ventas/{e.Venta}");
        Assert.Equal("anulada", venta!.Estado);
        Assert.Equal("Se equivocó de producto", venta.Anulacion!.Motivo);
        Assert.Equal("Luis", venta.Anulacion.PedidoPorNombre);
        Assert.Equal(e.Negocio.Sembrado.DuenoId, venta.Anulacion.AutorizadoPor);
        var productos = await e.Dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"{e.N}/productos");
        Assert.Equal(10m, productos!.Single().Existencias);
        Assert.Equal(5m, productos!.Single().Costo);
        var historial = await e.Dueno.GetFromJsonAsync<List<MovimientoDeInventario>>($"{e.N}/productos/{e.Tubo}/historial");
        Assert.Equal("anulacion", historial![0].Tipo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Sin_motivo_o_sin_autorizacion_de_un_dueno_no_se_anula(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        var sinMotivo = await Anular(luis, e, motivo: " ");
        var sinDueno = await Anular(luis, e, autorizadoPor: Guid.NewGuid());

        Assert.Equal(HttpStatusCode.BadRequest, sinMotivo.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, sinDueno.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_venta_ya_anulada_o_que_no_ha_subido_no_se_anula(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;

        var primera = await Anular(e.Dueno, e);
        var otraVez = await Anular(e.Dueno, e);
        var sinSubir = await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{Guid.NewGuid()}/anular", new { motivo = "x", autorizadoPor = e.Negocio.Sembrado.DuenoId });

        Assert.Equal(HttpStatusCode.OK, primera.StatusCode);
        Assert.Equal("ya_anulada", (await otraVez.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
        Assert.Equal(HttpStatusCode.NotFound, sinSubir.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_venta_con_devoluciones_no_se_anula_y_las_existencias_no_regresan_dos_veces(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{e.Venta}/devoluciones", new
        {
            turnoId = e.Turno, metodo = "Efectivo", autorizadoPor = e.Negocio.Sembrado.DuenoId,
            lineas = new[] { new { indice = 0, cantidad = 1m, destino = "existencias" } },
        });

        var respuesta = await Anular(e.Dueno, e);

        Assert.Equal("con_devoluciones", (await respuesta.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
        var productos = await e.Dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"{e.N}/productos");
        Assert.Equal(7m, productos!.Single().Existencias);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Con_el_turno_de_la_venta_ya_cortado_no_se_anula(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        await e.Caja.Subir(e.Negocio, OperacionesDeTurno.Corte(e.Turno, 0m, 0m, 0m));

        var respuesta = await Anular(e.Dueno, e);

        Assert.Equal("turno_cerrado", (await respuesta.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Las_ventas_de_un_cliente_se_buscan_por_cliente(string @base)
    {
        var e = await ConVenta(@base);
        await using var _ = e.Api;
        var rosa = (await (await e.Dueno.PostAsJsonAsync($"{e.N}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await e.Caja.Subir(e.Negocio, Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 12m, clienteId: rosa));
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        var ventas = await luis.GetFromJsonAsync<List<VentaAnulada>>($"{e.N}/ventas/cliente/{rosa}");

        Assert.Equal(["C1-0002"], ventas!.Select(v => v.Numero));
    }
}

public sealed record AnulacionVista(string Motivo, Guid PedidoPor, string PedidoPorNombre, Guid AutorizadoPor);

public sealed record VentaAnulada(Guid Id, string Numero, string Estado, AnulacionVista? Anulacion);

