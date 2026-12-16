using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 32: Ajustes con motivo fijo, Mínimo y Existencias bajas.</summary>
public class AjustesDeInventarioPruebas
{
    private static async Task<(ApiDePrueba, NegocioConCaja, HttpClient, HttpClient, Guid)> ConTubo(string @base, decimal existencias = 10m)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m });
        await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/entradas",
            new { lineas = new[] { new { productoId = tubo.Id, unidad = "m", cantidad = existencias, costo = 5m } } });
        return (api, negocio, dueno, caja, tubo.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_ajuste_por_merma_baja_existencias_al_costo_del_momento_y_sale_en_el_historial(string @base)
    {
        var (api, negocio, dueno, _, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var respuesta = await dueno.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "merma", cantidad = -2m });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var historial = await dueno.GetFromJsonAsync<List<AjusteEnHistorial>>($"{n}/productos/{tubo}/historial");
        Assert.Equal(("ajuste", -2m, 8m, 5m, "merma"), (historial![0].Tipo, historial[0].Cantidad, historial[0].ExistenciasDespues, historial[0].Costo!.Value, historial[0].Motivo));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_conteo_fisico_deja_las_existencias_en_lo_contado(string @base)
    {
        var (api, negocio, dueno, _, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        await dueno.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "conteo", contado = 7.5m });

        var historial = await dueno.GetFromJsonAsync<List<AjusteEnHistorial>>($"{n}/productos/{tubo}/historial");
        Assert.Equal((-2.5m, 7.5m), (historial![0].Cantidad, historial[0].ExistenciasDespues));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Otro_pide_nota_y_un_motivo_desconocido_se_rechaza(string @base)
    {
        var (api, negocio, dueno, _, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var sinNota = await dueno.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "otro", cantidad = 1m });
        var conNota = await dueno.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "otro", cantidad = 1m, nota = "Apareció en bodega" });
        var desconocido = await dueno.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "magia", cantidad = 1m });

        Assert.Equal(HttpStatusCode.BadRequest, sinNota.StatusCode);
        Assert.Equal(HttpStatusCode.OK, conNota.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, desconocido.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Existencias_bajas_trae_los_que_estan_en_o_bajo_su_minimo_y_los_negativos(string @base)
    {
        var (api, negocio, dueno, _, tubo) = await ConTubo(@base, existencias: 5m);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var lija = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Lija", unidadBase = "pza", precio = 3m });
        var bolsa = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Bolsa", unidadBase = "pza", precio = 1m, llevaExistencias = false });
        var clavo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Clavo", unidadBase = "pza", precio = 1m });
        await dueno.PutAsJsonAsync($"{n}/productos/{clavo.Id}/minimo", new { minimo = 3m });

        await dueno.PutAsJsonAsync($"{n}/productos/{tubo}/minimo", new { minimo = 5m });
        await dueno.PostAsJsonAsync($"{n}/productos/{lija.Id}/ajustes", new { motivo = "robo", cantidad = -2m });
        await dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = clavo.Id, unidad = "pza", cantidad = 10m, costo = 1m } } });

        var bajas = (await dueno.GetFromJsonAsync<List<ProductoBajo>>($"{n}/productos/existencias-bajas"))!;

        Assert.Equal(["Lija", "Tubo PVC"], bajas.Select(p => p.Nombre).Order());
        Assert.DoesNotContain(bajas, p => p.Id == bolsa.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Ajustes_minimo_y_existencias_bajas_son_del_dueno(string @base)
    {
        var (api, negocio, _, _, tubo) = await ConTubo(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.PostAsJsonAsync($"{n}/productos/{tubo}/ajustes", new { motivo = "merma", cantidad = -1m })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await luis.PutAsJsonAsync($"{n}/productos/{tubo}/minimo", new { minimo = 1m })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"{n}/productos/existencias-bajas")).StatusCode);
    }
}

public sealed record AjusteEnHistorial(string Tipo, decimal Cantidad, decimal ExistenciasDespues, decimal? Costo, string? Motivo, string? Nota);

public sealed record ProductoBajo(Guid Id, string Nombre, decimal Existencias, decimal? Minimo);
