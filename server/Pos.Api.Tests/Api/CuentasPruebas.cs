using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 22: Google, recuperar la contraseña, invitar a otro Dueño y avisos de dispositivo nuevo.</summary>
public class CuentasPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_entra_con_google_si_su_correo_esta_verificado(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio(correo: "beto@elclavo.gt");
        var cliente = api.CreateClient();

        var bueno = await cliente.PostAsJsonAsync("/sesiones/google", new { idToken = "google:beto@elclavo.gt" });
        var desconocido = await cliente.PostAsJsonAsync("/sesiones/google", new { idToken = "google:otro@gmail.com" });
        var invalido = await cliente.PostAsJsonAsync("/sesiones/google", new { idToken = "falso" });

        Assert.Equal(HttpStatusCode.OK, bueno.StatusCode);
        Assert.Equal(negocio.NegocioId, (await bueno.Content.ReadFromJsonAsync<SesionRespuesta>())!.NegocioId);
        Assert.Equal(HttpStatusCode.Unauthorized, desconocido.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, invalido.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Recupera_la_contrasena_con_un_enlace_al_correo_que_sirve_una_vez(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        await api.SembrarNegocio(correo: "beto@elclavo.gt", contrasena: "vieja-123");
        var cliente = api.CreateClient();

        var pedido = await cliente.PostAsJsonAsync("/sesiones/recuperar", new { correo = "BETO@elclavo.gt" });
        var token = api.Correo.UltimoToken("beto@elclavo.gt");
        var cambio = await cliente.PostAsJsonAsync("/sesiones/restablecer", new { token, contrasena = "nueva-456" });
        var otraVez = await cliente.PostAsJsonAsync("/sesiones/restablecer", new { token, contrasena = "otra-789" });

        Assert.Equal(HttpStatusCode.Accepted, pedido.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, cambio.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, otraVez.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await cliente.PostAsJsonAsync("/sesiones", new { correo = "beto@elclavo.gt", contrasena = "vieja-123" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK,
            (await cliente.PostAsJsonAsync("/sesiones", new { correo = "beto@elclavo.gt", contrasena = "nueva-456" })).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Pedir_recuperar_un_correo_que_no_existe_no_lo_delata(string @base)
    {
        await using var api = new ApiDePrueba(@base);

        var pedido = await api.CreateClient().PostAsJsonAsync("/sesiones/recuperar", new { correo = "nadie@nada.gt" });

        Assert.Equal(HttpStatusCode.Accepted, pedido.StatusCode);
        Assert.Empty(api.Correo.Enviados);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_invita_a_otro_dueno_por_correo_que_entra_con_su_cuenta_y_los_mismos_permisos(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var beto = await api.ClienteDelDueno(negocio);

        var invitacion = await beto.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/invitaciones", new { nombre = "Marta", correo = "marta@gmail.com" });
        var token = api.Correo.UltimoToken("marta@gmail.com");
        var aceptada = await api.CreateClient().PostAsJsonAsync("/invitaciones/aceptar",
            new { token, nombre = "Marta", correo = "marta@gmail.com", contrasena = "socia-123" });

        Assert.Equal(HttpStatusCode.Created, invitacion.StatusCode);
        Assert.Equal(HttpStatusCode.OK, aceptada.StatusCode);
        var sesion = await aceptada.Content.ReadFromJsonAsync<SesionRespuesta>();
        Assert.Equal(("Dueno", negocio.NegocioId), (sesion!.Rol, sesion.NegocioId));
        var marta = api.CreateClient();
        marta.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sesion.Token);
        Assert.Equal(HttpStatusCode.OK, (await marta.GetAsync($"/negocios/{negocio.NegocioId}/usuarios")).StatusCode);
        // La invitación sirve una sola vez.
        var otraVez = await api.CreateClient().PostAsJsonAsync("/invitaciones/aceptar",
            new { token, nombre = "Otro", correo = "otro@gmail.com", contrasena = "otro-1234" });
        Assert.Equal(HttpStatusCode.BadRequest, otraVez.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_invitacion_por_telefono_devuelve_el_enlace_para_compartirlo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var beto = await api.ClienteDelDueno(negocio);

        var respuesta = await beto.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/invitaciones", new { nombre = "Marta", telefono = "+502 5555 1234" });

        var invitacion = await respuesta.Content.ReadFromJsonAsync<InvitacionRespuesta>();
        Assert.Contains("token=", invitacion!.Enlace);
        Assert.Empty(api.Correo.Enviados);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Se_desactiva_a_otro_dueno_pero_nunca_al_titular(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var negocio = await api.SembrarNegocio();
        var beto = await api.ClienteDelDueno(negocio);
        await beto.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/invitaciones", new { nombre = "Marta", correo = "marta@gmail.com" });
        var aceptada = await api.CreateClient().PostAsJsonAsync("/invitaciones/aceptar",
            new { token = api.Correo.UltimoToken("marta@gmail.com"), nombre = "Marta", correo = "marta@gmail.com", contrasena = "socia-123" });
        var sesionMarta = await aceptada.Content.ReadFromJsonAsync<SesionRespuesta>();
        var marta = api.CreateClient();
        marta.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sesionMarta!.Token);

        var alTitular = await marta.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios/{negocio.DuenoId}/activo", new { activo = false });
        var aMarta = await beto.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios/{sesionMarta.UsuarioId}/activo", new { activo = false });

        Assert.Equal(HttpStatusCode.BadRequest, alTitular.StatusCode);
        Assert.Contains("dueno_titular", await alTitular.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.NoContent, aMarta.StatusCode);
        var usuarios = await beto.GetFromJsonAsync<List<UsuarioConTitular>>($"/negocios/{negocio.NegocioId}/usuarios");
        Assert.Contains(usuarios!, u => u is { Nombre: "Don Beto", Titular: true, Activo: true });
        Assert.Contains(usuarios!, u => u is { Nombre: "Marta", Titular: false, Activo: false });
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Avisa_por_correo_cuando_un_dispositivo_nuevo_entra_como_dueno(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        await api.SembrarNegocio(correo: "beto@elclavo.gt", contrasena: "secreta-123");
        var cliente = api.CreateClient();
        Task Entrar(string instalacion) =>
            cliente.PostAsJsonAsync("/sesiones", new { correo = "beto@elclavo.gt", contrasena = "secreta-123", instalacion });

        await Entrar("celular-de-beto");
        await Entrar("celular-de-beto");
        await Entrar("compu-desconocida");

        var avisos = api.Correo.Para("beto@elclavo.gt").ToList();
        Assert.Equal(2, avisos.Count);
        Assert.All(avisos, a => Assert.Contains("dispositivo nuevo", a.Asunto, StringComparison.OrdinalIgnoreCase));
    }
}

public sealed record InvitacionRespuesta(Guid Id, string Enlace);

public sealed record UsuarioConTitular(Guid Id, string Nombre, string Rol, bool Activo, bool Titular);
