using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 16: categorías y Diseño de caja por Caja.</summary>
public class CategoriasYDisenosPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_crea_categorias_las_asigna_y_bajan_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var bebidas = await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/categorias", new { nombre = "Bebidas" }))
            .Content.ReadFromJsonAsync<CategoriaRespuesta>();
        var refresco = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Refresco", unidadBase = "pza", precio = 7.5m, categoriaId = bebidas!.Id, color = "#E53935", foto = "iVBORw0KGgo=",
        });

        var bajada = await caja.GetFromJsonAsync<BajadaConCategorias>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal("Bebidas", Assert.Single(bajada!.Categorias).Nombre);
        var producto = Assert.Single(bajada.Productos);
        Assert.Equal((bebidas.Id, "#E53935", "iVBORw0KGgo="), (producto.CategoriaId!.Value, producto.Color, producto.Foto));
        Assert.Equal(refresco.Id, producto.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_categoria_que_no_existe_no_se_asigna(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var respuesta = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos",
            new { nombre = "Refresco", unidadBase = "pza", precio = 7.5m, categoriaId = Guid.NewGuid() });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Cada_caja_tiene_su_diseno_de_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja1) = await api.NegocioConCaja();
        var segunda = await api.RegistrarDispositivo(dueno, negocio.Sembrado, "Caja");
        var caja2 = api.ClienteDeLaCaja(segunda);
        var pan = await api.CrearProducto(dueno, negocio.Sembrado, "Pan", "pza", 1.5m);
        var cafe = await api.CrearProducto(dueno, negocio.Sembrado, "Café", "pza", 5m);

        await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos/{negocio.Caja.Id}/diseno",
            new { tipo = "Botones", tamano = "Grande", orden = new[] { cafe.Id, pan.Id } });
        await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos/{segunda.Id}/diseno",
            new { tipo = "Lista", mostrarExistencias = true });

        var bajada1 = await caja1.GetFromJsonAsync<BajadaConDiseno>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        var bajada2 = await caja2.GetFromJsonAsync<BajadaConDiseno>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal(("Botones", "Grande"), (bajada1!.Dispositivo.Diseno!.Tipo, bajada1.Dispositivo.Diseno.Tamano));
        Assert.Equal([cafe.Id, pan.Id], bajada1.Dispositivo.Diseno.Orden);
        Assert.Equal(("Lista", true), (bajada2!.Dispositivo.Diseno!.Tipo, bajada2.Dispositivo.Diseno.MostrarExistencias));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_ve_sus_dispositivos_con_su_diseno_y_sin_token(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        await api.RegistrarDispositivo(dueno, negocio.Sembrado, "Caja");

        var lista = await dueno.GetFromJsonAsync<List<DispositivoListado>>($"/negocios/{negocio.NegocioId}/dispositivos");

        Assert.Equal(["Caja 1", "Caja 2"], lista!.Select(d => d.Nombre).Order());
        Assert.All(lista!, d => Assert.Null(d.Token));
        Assert.All(lista!, d => Assert.Equal("Botones", d.Diseno!.Tipo));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_dispositivo_solo_administrar_no_tiene_diseno_de_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var admin = await api.RegistrarDispositivo(dueno, negocio.Sembrado, "SoloAdministrar");

        var respuesta = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos/{admin.Id}/diseno", new { tipo = "Lista" });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }
}

public sealed record DispositivoListado(Guid Id, string Nombre, DisenoRespuesta? Diseno, string? Token);

public sealed record CategoriaRespuesta(Guid Id, string Nombre);

public sealed record ProductoConBoton(Guid Id, Guid? CategoriaId, string? Color, string? Foto);

public sealed record BajadaConCategorias(List<CategoriaRespuesta> Categorias, List<ProductoConBoton> Productos);

public sealed record DisenoRespuesta(string Tipo, string Tamano, bool MostrarExistencias, List<Guid> Orden);

public sealed record DispositivoConDiseno(Guid Id, DisenoRespuesta? Diseno);

public sealed record BajadaConDiseno(DispositivoConDiseno Dispositivo);
