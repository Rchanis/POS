using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 01: el Dueño sembrado entra y ve su Negocio, y solo el suyo.</summary>
public class SesionesPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_sembrado_entra_y_ve_el_nombre_de_su_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio(nombre: "Ferretería El Clavo");
        var cliente = await api.ClienteDelDueno(negocio);

        var respuesta = await cliente.GetFromJsonAsync<NegocioRespuesta>($"/negocios/{negocio.NegocioId}");

        Assert.Equal("Ferretería El Clavo", respuesta!.Nombre);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_contrasena_equivocada_no_entra_y_da_un_error_claro(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();

        var respuesta = await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = negocio.Correo, contrasena = "otra" });

        Assert.Equal(HttpStatusCode.Unauthorized, respuesta.StatusCode);
        var error = await respuesta.Content.ReadFromJsonAsync<ErrorRespuesta>();
        Assert.Equal("credenciales_invalidas", error!.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_correo_que_no_existe_da_el_mismo_error(string @base)
    {
        await using var api = new ApiDePrueba(@base);

        var respuesta = await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "nadie@x.gt", contrasena = "x" });

        Assert.Equal(HttpStatusCode.Unauthorized, respuesta.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_dueno_no_puede_leer_otro_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var mio = await api.SembrarNegocio("Tienda Mía", "yo@x.gt");
        var ajeno = await api.SembrarNegocio("Tienda Ajena", "otro@x.gt");
        var cliente = await api.ClienteDelDueno(mio);

        var respuesta = await cliente.GetAsync($"/negocios/{ajeno.NegocioId}");

        Assert.Equal(HttpStatusCode.Forbidden, respuesta.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Sin_sesion_no_se_lee_ningun_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = api.CreateClient();
        cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "inventado");

        var respuesta = await cliente.GetAsync($"/negocios/{negocio.NegocioId}");

        Assert.Equal(HttpStatusCode.Unauthorized, respuesta.StatusCode);
    }
}

public sealed record NegocioRespuesta(Guid Id, string Nombre);

public sealed record ErrorRespuesta(string Codigo, string Mensaje);
