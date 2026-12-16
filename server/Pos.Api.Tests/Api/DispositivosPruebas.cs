using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 04: registrar el dispositivo como Caja o Solo administrar, y bajar el catálogo.</summary>
public class DispositivosPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_primera_caja_es_caja_1_con_serie_c1_y_la_segunda_caja_2(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);

        var primera = await api.RegistrarDispositivo(cliente, negocio, "Caja");
        var admin = await api.RegistrarDispositivo(cliente, negocio, "SoloAdministrar");
        var segunda = await api.RegistrarDispositivo(cliente, negocio, "Caja");

        Assert.Equal(("Caja 1", "C1"), (primera.Nombre, primera.Serie));
        Assert.Equal(("Caja 2", "C2"), (segunda.Nombre, segunda.Serie));
        Assert.Null(admin.Serie);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_caja_se_puede_renombrar_sin_cambiar_su_serie(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var cliente = await api.ClienteDelDueno(negocio);
        var caja = await api.RegistrarDispositivo(cliente, negocio, "Caja");

        var respuesta = await cliente.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos/{caja.Id}", new { nombre = "Mostrador" });

        var renombrada = await respuesta.Content.ReadFromJsonAsync<DispositivoRespuesta>();
        Assert.Equal(("Mostrador", "C1"), (renombrada!.Nombre, renombrada.Serie));
        var bajada = await api.ClienteDeLaCaja(caja).GetFromJsonAsync<BajadaRespuesta>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal("Mostrador", bajada!.Dispositivo.Nombre);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_api_autentica_cada_dispositivo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var otro = await api.SembrarNegocio("Otro", "otro@x.gt");
        var caja = await api.RegistrarDispositivo(await api.ClienteDelDueno(negocio), negocio, "Caja");
        var falsa = api.CreateClient();
        falsa.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "inventado");

        Assert.Equal(HttpStatusCode.Unauthorized, (await falsa.GetAsync($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,
            (await api.ClienteDeLaCaja(caja).GetAsync($"/negocios/{otro.NegocioId}/caja/bajada?marca=0")).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_caja_baja_el_catalogo_y_la_siguiente_bajada_solo_trae_cambios(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio("Tienda Doña Mari");
        var dueno = await api.ClienteDelDueno(negocio);
        var caja = await api.RegistrarDispositivo(dueno, negocio, "Caja");
        var refresco = await api.CrearProducto(dueno, negocio, "Refresco", "pza", 7.50m);
        await api.CrearProducto(dueno, negocio, "Pan dulce", "pza", 1.50m);
        var deLaCaja = api.ClienteDeLaCaja(caja);

        var primera = await deLaCaja.GetFromJsonAsync<BajadaRespuesta>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");

        Assert.Equal(["Refresco", "Pan dulce"], primera!.Productos.Select(p => p.Nombre));
        Assert.Equal("Tienda Doña Mari", primera.Negocio.Nombre);
        Assert.Equal("General", primera.Negocio.Regimen);
        Assert.Equal(("Caja 1", "C1"), (primera.Dispositivo.Nombre, primera.Dispositivo.Serie));

        await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/productos/{refresco.Id}", new { nombre = "Refresco 600 ml", precio = 8m });
        var segunda = await deLaCaja.GetFromJsonAsync<BajadaRespuesta>($"/negocios/{negocio.NegocioId}/caja/bajada?marca={primera.Marca}");

        Assert.Equal("Refresco 600 ml", Assert.Single(segunda!.Productos).Nombre);
        Assert.True(segunda.Marca > primera.Marca);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Registrar_un_dispositivo_es_solo_del_dueno_con_sesion(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();

        var respuesta = await api.CreateClient().PostAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos", new { tipo = "Caja" });

        Assert.Equal(HttpStatusCode.Unauthorized, respuesta.StatusCode);
    }
}
