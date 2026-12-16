using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 03: el Dueño crea y edita Productos simples.</summary>
public class ProductosPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_crea_un_producto_y_aparece_en_su_lista(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);

        var creado = await cliente.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos",
            new { nombre = "Refresco 600 ml", unidadBase = "pza", precio = 7.50m });

        Assert.Equal(HttpStatusCode.Created, creado.StatusCode);
        var lista = await cliente.GetFromJsonAsync<List<ProductoRespuesta>>($"/negocios/{negocio.NegocioId}/productos");
        var producto = Assert.Single(lista!);
        Assert.Equal("Refresco 600 ml", producto.Nombre);
        Assert.Equal("pza", producto.UnidadBase.Codigo);
        Assert.Equal(7.50m, producto.Precio);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Faltar_un_campo_dice_que_falta_y_no_guarda(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);

        var respuesta = await cliente.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", new { nombre = "  " });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
        var error = await respuesta.Content.ReadFromJsonAsync<ErrorDeCampos>();
        Assert.Equal("faltan_campos", error!.Codigo);
        Assert.Equal(["nombre", "unidadBase", "precio"], error.Campos);
        Assert.Empty((await cliente.GetFromJsonAsync<List<ProductoRespuesta>>($"/negocios/{negocio.NegocioId}/productos"))!);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_unidad_que_no_existe_no_se_acepta(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);

        var respuesta = await cliente.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos",
            new { nombre = "Cosa", unidadBase = "furlong", precio = 1m });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_edita_nombre_y_precio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);
        var creado = await (await cliente.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos",
            new { nombre = "Tubo", unidadBase = "m", precio = 12m })).Content.ReadFromJsonAsync<ProductoRespuesta>();

        var editado = await cliente.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/productos/{creado!.Id}",
            new { nombre = "Tubo PVC 1/2\"", precio = 13.25m });

        Assert.Equal(HttpStatusCode.OK, editado.StatusCode);
        var producto = Assert.Single((await cliente.GetFromJsonAsync<List<ProductoRespuesta>>($"/negocios/{negocio.NegocioId}/productos"))!);
        Assert.Equal("Tubo PVC 1/2\"", producto.Nombre);
        Assert.Equal(13.25m, producto.Precio);
        Assert.Equal("m", producto.UnidadBase.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_dueno_no_ve_ni_edita_productos_de_otro_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var mio = await api.SembrarNegocio("Mío", "yo@x.gt");
        var ajeno = await api.SembrarNegocio("Ajeno", "otro@x.gt");
        var clienteAjeno = await api.ClienteDelDueno(ajeno);
        var productoAjeno = await (await clienteAjeno.PostAsJsonAsync($"/negocios/{ajeno.NegocioId}/productos",
            new { nombre = "Tubo", unidadBase = "m", precio = 12m })).Content.ReadFromJsonAsync<ProductoRespuesta>();
        var cliente = await api.ClienteDelDueno(mio);

        var editar = await cliente.PutAsJsonAsync($"/negocios/{mio.NegocioId}/productos/{productoAjeno!.Id}",
            new { nombre = "Robado", precio = 1m });

        Assert.Equal(HttpStatusCode.NotFound, editar.StatusCode);
        Assert.Empty((await cliente.GetFromJsonAsync<List<ProductoRespuesta>>($"/negocios/{mio.NegocioId}/productos"))!);
    }
}

public sealed record UnidadRespuesta(string Codigo, string Nombre, string Plural, int Decimales);

public sealed record ProductoRespuesta(Guid Id, string Nombre, UnidadRespuesta UnidadBase, decimal? Precio);

public sealed record ErrorDeCampos(string Codigo, string Mensaje, string[] Campos);
