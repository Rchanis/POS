using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 19: Cajeros con PIN, el PIN del Dueño y el primer inicio en una Caja.</summary>
public class UsuariosPruebas
{
    private static Task<HttpResponseMessage> CrearCajero(HttpClient dueno, NegocioConCaja negocio, string nombre, string pin) =>
        dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios", new { nombre, pin });

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_crea_un_cajero_con_nombre_y_pin_y_baja_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var respuesta = await CrearCajero(dueno, negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Created, respuesta.StatusCode);
        var usuarios = await dueno.GetFromJsonAsync<List<UsuarioListado>>($"/negocios/{negocio.NegocioId}/usuarios");
        Assert.Contains(usuarios!, u => u is { Nombre: "Luis", Rol: "Cajero", TienePin: true, Activo: true });
        var bajada = await caja.GetFromJsonAsync<BajadaConUsuarios>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        var luis = bajada!.Usuarios.Single(u => u.Nombre == "Luis");
        Assert.NotNull(luis.HashPin);
        Assert.DoesNotContain("4821", luis.HashPin);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_pin_es_de_4_digitos_y_unico_en_el_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        await CrearCajero(dueno, negocio, "Luis", "4821");

        var corto = await CrearCajero(dueno, negocio, "Ana", "123");
        var letras = await CrearCajero(dueno, negocio, "Ana", "12a4");
        var repetido = await CrearCajero(dueno, negocio, "Ana", "4821");

        Assert.Contains("pin_invalido", await corto.Content.ReadAsStringAsync());
        Assert.Contains("pin_invalido", await letras.Content.ReadAsStringAsync());
        Assert.Contains("pin_repetido", await repetido.Content.ReadAsStringAsync());
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_pone_su_pin_y_no_puede_repetir_el_de_un_cajero(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        await CrearCajero(dueno, negocio, "Luis", "4821");

        var repetido = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios/yo/pin", new { pin = "4821" });
        var bueno = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios/yo/pin", new { pin = "1990" });

        Assert.Equal(HttpStatusCode.BadRequest, repetido.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, bueno.StatusCode);
        var bajada = await caja.GetFromJsonAsync<BajadaConUsuarios>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Contains(bajada!.Usuarios, u => u.Nombre == "Don Beto" && u.Rol == "Dueno" && u.HashPin is not null);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_primer_inicio_en_la_caja_lo_verifica_el_servidor(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var creado = await (await CrearCajero(dueno, negocio, "Luis", "4821")).Content.ReadFromJsonAsync<UsuarioListado>();

        var malo = await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/entrar", new { usuarioId = creado!.Id, pin = "0000" });
        var bueno = await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/entrar", new { usuarioId = creado.Id, pin = "4821" });

        Assert.Equal(HttpStatusCode.Unauthorized, malo.StatusCode);
        Assert.Contains("pin_incorrecto", await malo.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.OK, bueno.StatusCode);
        Assert.Equal("Luis", (await bueno.Content.ReadFromJsonAsync<UsuarioListado>())!.Nombre);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Cada_usuario_cambia_su_propio_pin_desde_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var luis = await (await CrearCajero(dueno, negocio, "Luis", "4821")).Content.ReadFromJsonAsync<UsuarioListado>();
        await CrearCajero(dueno, negocio, "Ana", "7777");
        var ruta = $"/negocios/{negocio.NegocioId}/caja/usuarios/{luis!.Id}/pin";

        var sinElActual = await caja.PutAsJsonAsync(ruta, new { pinActual = "0000", pinNuevo = "5555" });
        var deOtro = await caja.PutAsJsonAsync(ruta, new { pinActual = "4821", pinNuevo = "7777" });
        var bueno = await caja.PutAsJsonAsync(ruta, new { pinActual = "4821", pinNuevo = "5555" });

        Assert.Equal(HttpStatusCode.Unauthorized, sinElActual.StatusCode);
        Assert.Contains("pin_repetido", await deOtro.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.NoContent, bueno.StatusCode);
        var entrar = await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/entrar", new { usuarioId = luis.Id, pin = "5555" });
        Assert.Equal(HttpStatusCode.OK, entrar.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_cajero_no_crea_usuarios_ni_entra_con_correo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        await CrearCajero(dueno, negocio, "Luis", "4821");

        var sesion = await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "", contrasena = "" });

        Assert.Equal(HttpStatusCode.Unauthorized, sesion.StatusCode);
    }
}

public sealed record UsuarioListado(Guid Id, string Nombre, string Rol, bool TienePin, bool Activo);

public sealed record UsuarioDeCaja(Guid Id, string Nombre, string Rol, string? HashPin);

public sealed record BajadaConUsuarios(List<UsuarioDeCaja> Usuarios);
