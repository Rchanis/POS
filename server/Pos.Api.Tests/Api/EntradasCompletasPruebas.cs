using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 33: Entradas sin costo, completar el Costo, anular una Entrada y cambiar el Costo a mano.</summary>
public class EntradasCompletasPruebas
{
    /// <summary>Tubo PVC a Q12/m con 10 m a Q5.</summary>
    private static async Task<(ApiDePrueba, NegocioConCaja, HttpClient, Guid)> ConTubo(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m });
        await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/entradas",
            new { lineas = new[] { new { productoId = tubo.Id, unidad = "m", cantidad = 10m, costo = 5m } } });
        return (api, negocio, dueno, tubo.Id);
    }

    private static async Task<ProductoConExistencias> Tubo(HttpClient dueno, NegocioConCaja negocio) =>
        (await dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"/negocios/{negocio.NegocioId}/productos"))!.Single();

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_entrada_del_cajero_queda_sin_costo_y_al_completarlo_se_promedia_con_el_costo_de_ese_momento(string @base)
    {
        var (api, negocio, dueno, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");
        await luis.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = tubo, unidad = "m", cantidad = 10m, costo = 99m } } });

        var sinCosto = (await dueno.GetFromJsonAsync<List<EntradaSinCosto>>($"{n}/entradas/sin-costo"))!;
        var respuesta = await dueno.PutAsJsonAsync($"{n}/entradas/{sinCosto.Single().Id}/costos", new { lineas = new[] { new { indice = 0, costo = 7m } } });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var margenes = (await respuesta.Content.ReadFromJsonAsync<List<MargenDeLinea>>())!;
        Assert.Equal((5m, 6m, 12m), (margenes.Single().CostoAnterior!.Value, margenes.Single().CostoNuevo!.Value, margenes.Single().Precio!.Value));
        Assert.True(margenes.Single().MargenBaja);
        Assert.Equal(6m, (await Tubo(dueno, negocio)).Costo);
        Assert.Empty((await dueno.GetFromJsonAsync<List<EntradaSinCosto>>($"{n}/entradas/sin-costo"))!);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Anular_una_entrada_resta_sus_existencias_y_no_recalcula_el_costo(string @base)
    {
        var (api, negocio, dueno, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var entrada = await (await dueno.PostAsJsonAsync($"{n}/entradas",
            new { lineas = new[] { new { productoId = tubo, unidad = "m", cantidad = 10m, costo = 7m } } })).Content.ReadFromJsonAsync<EntradaSinCosto>();

        Assert.Equal(entrada!.Id, (await dueno.GetFromJsonAsync<List<EntradaSinCosto>>($"{n}/entradas"))![0].Id);
        var anular = await dueno.PostAsync($"{n}/entradas/{entrada.Id}/anular", null);
        var otraVez = await dueno.PostAsync($"{n}/entradas/{entrada.Id}/anular", null);

        Assert.Equal(HttpStatusCode.NoContent, anular.StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, otraVez.StatusCode);
        var producto = await Tubo(dueno, negocio);
        Assert.Equal((10m, 6m), (producto.Existencias, producto.Costo!.Value));
        var historial = await dueno.GetFromJsonAsync<List<AjusteEnHistorial>>($"{n}/productos/{tubo}/historial");
        Assert.Equal(("anulacionEntrada", -10m), (historial![0].Tipo, historial[0].Cantidad));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Cambiar_el_costo_a_mano_queda_en_el_historial(string @base)
    {
        var (api, negocio, dueno, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var respuesta = await dueno.PutAsJsonAsync($"{n}/productos/{tubo}/costo", new { costo = 5.5m });

        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        Assert.Equal(5.5m, (await Tubo(dueno, negocio)).Costo);
        var historial = await dueno.GetFromJsonAsync<List<AjusteEnHistorial>>($"{n}/productos/{tubo}/historial");
        Assert.Equal(("costo", 0m, 5.5m), (historial![0].Tipo, historial[0].Cantidad, historial[0].Costo!.Value));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_edita_el_precio_desde_la_entrada(string @base)
    {
        var (api, negocio, dueno, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var respuesta = await dueno.PutAsJsonAsync($"{n}/productos/{tubo}/precio", new { precio = 14m });

        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        var productos = await dueno.GetFromJsonAsync<List<ProductoCreado>>($"{n}/productos");
        Assert.Equal(14m, productos!.Single().Precio);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Completar_costos_anular_entradas_y_costo_a_mano_son_del_dueno(string @base)
    {
        var (api, negocio, _, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"{n}/entradas/sin-costo")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await luis.PutAsJsonAsync($"{n}/productos/{tubo}/costo", new { costo = 1m })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await luis.PutAsJsonAsync($"{n}/productos/{tubo}/precio", new { precio = 1m })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await luis.PostAsync($"{n}/entradas/{Guid.NewGuid()}/anular", null)).StatusCode);
    }
}

public sealed record EntradaSinCosto(Guid Id);

public sealed record MargenDeLinea(Guid ProductoId, decimal? CostoAnterior, decimal? CostoNuevo, decimal? Precio, decimal? MargenAnterior, decimal? MargenNuevo, bool MargenBaja);
