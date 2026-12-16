using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 34: Conteos parciales sin detener la venta; el Cajero cuenta a ciegas y el Dueño aplica.</summary>
public class ConteosPruebas
{
    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Tubo, Guid Lija, Guid Bolsa)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";
    }

    /// <summary>Tubo (10 m) y Lija (20 pza) llevan Existencias; la Bolsa no.</summary>
    private static async Task<Escenario> ConProductos(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m });
        var lija = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Lija", unidadBase = "pza", precio = 3m });
        var bolsa = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Bolsa", unidadBase = "pza", precio = 1m, llevaExistencias = false });
        await dueno.PostAsJsonAsync($"{n}/entradas", new
        {
            lineas = new object[]
            {
                new { productoId = tubo.Id, unidad = "m", cantidad = 10m, costo = 5m },
                new { productoId = lija.Id, unidad = "pza", cantidad = 20m, costo = 1m },
            },
        });
        return new Escenario(api, negocio, dueno, caja, tubo.Id, lija.Id, bolsa.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Contar_todos_deja_fuera_los_productos_sin_existencias_y_el_cajero_cuenta_a_ciegas(string @base)
    {
        var e = await ConProductos(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        var conteo = await (await luis.PostAsJsonAsync($"{e.N}/conteos", new { todos = true })).Content.ReadFromJsonAsync<ConteoVista>();
        var visto = await luis.GetFromJsonAsync<ConteoVista>($"{e.N}/conteos/{conteo!.Id}");
        var delDueno = await e.Dueno.GetFromJsonAsync<ConteoVista>($"{e.N}/conteos/{conteo.Id}");

        Assert.Equal(["Lija", "Tubo PVC"], visto!.Lineas.Select(l => l.Nombre).Order());
        Assert.All(visto.Lineas, l => Assert.Null(l.Existencias));
        Assert.Contains(delDueno!.Lineas, l => l.Existencias == 10m);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_diferencia_es_contra_las_existencias_del_momento_en_que_se_conto(string @base)
    {
        var e = await ConProductos(@base);
        await using var _ = e.Api;
        var conteo = await (await e.Dueno.PostAsJsonAsync($"{e.N}/conteos", new { productoIds = new[] { e.Tubo } })).Content.ReadFromJsonAsync<ConteoVista>();

        // Se cuentan 9 m (falta 1 m); después se venden 3 m, y entonces se aplica.
        await e.Dueno.PutAsJsonAsync($"{e.N}/conteos/{conteo!.Id}/lineas/{e.Tubo}", new { contado = 9m });
        var turno = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 36m, productoId: e.Tubo, cantidad: 3m, unidad: "m"));
        var aplicar = await e.Dueno.PostAsJsonAsync($"{e.N}/conteos/{conteo.Id}/aplicar", new { });

        Assert.Equal(HttpStatusCode.OK, aplicar.StatusCode);
        var historial = await e.Dueno.GetFromJsonAsync<List<AjusteEnHistorial>>($"{e.N}/productos/{e.Tubo}/historial");
        Assert.Equal(("ajuste", "conteo", -1m, 6m), (historial![0].Tipo, historial[0].Motivo, historial[0].Cantidad, historial[0].ExistenciasDespues));
        Assert.Equal("aplicado", (await e.Dueno.GetFromJsonAsync<ConteoVista>($"{e.N}/conteos/{conteo.Id}"))!.Estado);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_avance_se_guarda_el_cajero_manda_a_revisar_por_partes_y_el_dueno_aplica_por_producto(string @base)
    {
        var e = await ConProductos(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");
        var conteo = await (await luis.PostAsJsonAsync($"{e.N}/conteos", new { todos = true })).Content.ReadFromJsonAsync<ConteoVista>();

        await luis.PutAsJsonAsync($"{e.N}/conteos/{conteo!.Id}/lineas/{e.Lija}", new { contado = 18m });
        await luis.PostAsJsonAsync($"{e.N}/conteos/{conteo.Id}/revisar", new { productoIds = new[] { e.Lija } });
        var abiertos = await e.Dueno.GetFromJsonAsync<List<ConteoVista>>($"{e.N}/conteos");
        var cajeroNoAplica = await luis.PostAsJsonAsync($"{e.N}/conteos/{conteo.Id}/aplicar", new { });
        await e.Dueno.PostAsJsonAsync($"{e.N}/conteos/{conteo.Id}/aplicar", new { productoIds = new[] { e.Lija } });

        var linea = abiertos!.Single().Lineas.Single(l => l.ProductoId == e.Lija);
        Assert.Equal((18m, true), (linea.Contado!.Value, linea.EnRevision));
        Assert.Equal(HttpStatusCode.Forbidden, cajeroNoAplica.StatusCode);
        var despues = await e.Dueno.GetFromJsonAsync<ConteoVista>($"{e.N}/conteos/{conteo.Id}");
        Assert.Equal("abierto", despues!.Estado);
        Assert.True(despues.Lineas.Single(l => l.ProductoId == e.Lija).Aplicada);
        var lija = (await e.Dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"{e.N}/productos"))!.Single(p => p.Id == e.Lija);
        Assert.Equal(18m, lija.Existencias);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Se_eligen_por_categoria_o_existencias_bajas(string @base)
    {
        var e = await ConProductos(@base);
        await using var _ = e.Api;
        var categoria = await (await e.Dueno.PostAsJsonAsync($"{e.N}/categorias", new { nombre = "Plomería" })).Content.ReadFromJsonAsync<CategoriaCreada>();
        await e.Api.GuardarProductoCompleto(e.Dueno, e.Negocio, e.Tubo, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m, categoriaId = categoria!.Id });
        await e.Dueno.PutAsJsonAsync($"{e.N}/productos/{e.Lija}/minimo", new { minimo = 25m });

        var porCategoria = await (await e.Dueno.PostAsJsonAsync($"{e.N}/conteos", new { categoriaId = categoria.Id })).Content.ReadFromJsonAsync<ConteoVista>();
        var bajas = await (await e.Dueno.PostAsJsonAsync($"{e.N}/conteos", new { existenciasBajas = true })).Content.ReadFromJsonAsync<ConteoVista>();

        Assert.Equal(["Tubo PVC"], porCategoria!.Lineas.Select(l => l.Nombre));
        Assert.Equal(["Lija"], bajas!.Lineas.Select(l => l.Nombre));
    }
}

public sealed record LineaDeConteoVista(Guid ProductoId, string Nombre, decimal? Existencias, decimal? Contado, bool EnRevision, bool Aplicada);

public sealed record ConteoVista(Guid Id, string Estado, List<LineaDeConteoVista> Lineas);

public sealed record CategoriaCreada(Guid Id);
