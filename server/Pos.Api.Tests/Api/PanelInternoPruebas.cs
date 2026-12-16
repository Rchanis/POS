using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 37: el panel interno de soporte, con su propia clave.</summary>
public class PanelInternoPruebas
{
    private static HttpClient Soporte(ApiDePrueba api)
    {
        var cliente = api.CreateClient();
        cliente.DefaultRequestHeaders.Add("X-Clave-Soporte", ApiDePrueba.ClaveDeSoporte);
        return cliente;
    }

    private static async Task<NegocioCreadoPorSoporte> CrearNegocio(HttpClient soporte, string correo = "rosa@tienda.gt") =>
        (await (await soporte.PostAsJsonAsync("/soporte/negocios", new
        {
            nombre = "Tienda Doña Rosa", duenoNombre = "Rosa Pérez", correo, telefono = "55551234", plan = "Básico", dpi = "1234 56789 0101",
        })).Content.ReadFromJsonAsync<NegocioCreadoPorSoporte>())!;

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Soporte_crea_un_negocio_y_el_dueno_pone_su_contrasena_con_el_enlace(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var soporte = Soporte(api);

        var creado = await CrearNegocio(soporte);
        var token = api.Correo.UltimoToken("rosa@tienda.gt");
        var poner = await api.CreateClient().PostAsJsonAsync("/sesiones/restablecer", new { token, contrasena = "nueva-clave-1" });
        var entrar = await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "rosa@tienda.gt", contrasena = "nueva-clave-1" });

        Assert.Equal(HttpStatusCode.NoContent, poner.StatusCode);
        Assert.Equal(HttpStatusCode.OK, entrar.StatusCode);
        var negocios = await soporte.GetFromJsonAsync<List<NegocioEnPanel>>("/soporte/negocios");
        Assert.Contains(negocios!, n => n.Id == creado.NegocioId && n.Plan == "Básico" && n.TitularCorreo == "rosa@tienda.gt");
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Sin_la_clave_de_soporte_no_se_entra(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (_, dueno, _) = await api.NegocioConCaja();
        var otro = api.CreateClient();
        otro.DefaultRequestHeaders.Add("X-Clave-Soporte", "adivinada");

        Assert.Equal(HttpStatusCode.Unauthorized, (await api.CreateClient().GetAsync("/soporte/negocios")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await otro.GetAsync("/soporte/negocios")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await dueno.GetAsync("/soporte/negocios")).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Soporte_marca_un_pago(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var soporte = Soporte(api);
        var creado = await CrearNegocio(soporte);

        var pago = await soporte.PostAsJsonAsync($"/soporte/negocios/{creado.NegocioId}/pagos", new { pagadoHasta = "2027-01-31", monto = 150m });

        Assert.Equal(HttpStatusCode.NoContent, pago.StatusCode);
        var negocio = (await soporte.GetFromJsonAsync<List<NegocioEnPanel>>("/soporte/negocios"))!.Single(n => n.Id == creado.NegocioId);
        Assert.Equal(new DateOnly(2027, 1, 31), negocio.PagadoHasta);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Soporte_cambia_el_dueno_titular(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PostAsJsonAsync($"{n}/invitaciones", new { nombre = "Ana", correo = "ana@elclavo.gt" });
        await api.CreateClient().PostAsJsonAsync("/invitaciones/aceptar",
            new { token = api.Correo.UltimoToken("ana@elclavo.gt"), nombre = "Ana", correo = "ana@elclavo.gt", contrasena = "clave-de-ana" });
        var ana = (await dueno.GetFromJsonAsync<List<UsuarioListado>>($"{n}/usuarios"))!.Single(u => u.Nombre == "Ana");

        var cambio = await Soporte(api).PutAsJsonAsync($"/soporte/negocios/{negocio.NegocioId}/titular", new { usuarioId = ana.Id });

        Assert.Equal(HttpStatusCode.NoContent, cambio.StatusCode);
        Assert.False((await api.Repositorios.Usuarios.Obtener(negocio.Sembrado.DuenoId))!.Titular);
        Assert.True((await api.Repositorios.Usuarios.Obtener(ana.Id))!.Titular);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Soporte_recupera_la_cuenta_verificando_dpi_y_nit(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var soporte = Soporte(api);
        var creado = await CrearNegocio(soporte);
        var token = api.Correo.UltimoToken("rosa@tienda.gt");
        await api.CreateClient().PostAsJsonAsync("/sesiones/restablecer", new { token, contrasena = "nueva-clave-1" });
        var rosa = (await (await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "rosa@tienda.gt", contrasena = "nueva-clave-1" }))
            .Content.ReadFromJsonAsync<SesionDePrueba>())!;
        var duena = api.CreateClient();
        duena.DefaultRequestHeaders.Authorization = new("Bearer", rosa.Token);
        await duena.PutAsJsonAsync($"/negocios/{creado.NegocioId}/datos-fiscales", new { nit = "1234567-8", razonSocial = "Rosa Pérez", regimen = "General" });

        var malDpi = await soporte.PostAsJsonAsync($"/soporte/negocios/{creado.NegocioId}/recuperar",
            new { dpi = "9999 99999 9999", nit = "1234567-8", correoNuevo = "rosa.nueva@tienda.gt" });
        var bien = await soporte.PostAsJsonAsync($"/soporte/negocios/{creado.NegocioId}/recuperar",
            new { dpi = "1234567890101", nit = "12345678", correoNuevo = "rosa.nueva@tienda.gt" });

        Assert.Equal(HttpStatusCode.BadRequest, malDpi.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, bien.StatusCode);
        var nuevoToken = api.Correo.UltimoToken("rosa.nueva@tienda.gt");
        Assert.Equal(HttpStatusCode.NoContent,
            (await api.CreateClient().PostAsJsonAsync("/sesiones/restablecer", new { token = nuevoToken, contrasena = "otra-clave-2" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK,
            (await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "rosa.nueva@tienda.gt", contrasena = "otra-clave-2" })).StatusCode);
    }
}

public sealed record NegocioCreadoPorSoporte(Guid NegocioId, Guid DuenoId);

public sealed record NegocioEnPanel(Guid Id, string Nombre, string? Plan, DateOnly? PagadoHasta, string? TitularCorreo);

public sealed record SesionDePrueba(string Token);
