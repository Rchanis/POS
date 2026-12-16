using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Pos.Api.Negocios;
using Pos.Api.Repositorios;

namespace Pos.Api.Tests.Apoyo;

/// <summary>
/// Levanta la API completa en memoria del proceso, con la versión pedida de la capa de repositorios.
/// Es el modelo para las pruebas de la API: se siembra lo necesario y se llama a la API como lo hará la app.
/// </summary>
public sealed class ApiDePrueba : WebApplicationFactory<Program>
{
    private readonly string _base;
    private readonly string? _conexion;

    public ApiDePrueba(string @base)
    {
        _base = @base;
        _conexion = @base == Bases.Postgres ? Bases.NuevoEsquemaPostgres() : null;
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("Repositorios", _base);
        if (_conexion is not null) builder.UseSetting("ConnectionStrings:Pos", _conexion);
    }

    public IRepositorios Repositorios => Services.GetRequiredService<IRepositorios>();

    /// <summary>Siembra un Negocio con su Dueño titular, como se hace a mano antes del panel interno.</summary>
    public async Task<NegocioSembrado> SembrarNegocio(
        string nombre = "Ferretería El Clavo", string correo = "dueno@elclavo.gt", string contrasena = "secreta-123")
    {
        var siembra = new Siembra(Repositorios);
        var negocio = await siembra.SembrarNegocio(nombre, "Don Beto", correo, contrasena);
        return new NegocioSembrado(negocio.NegocioId, negocio.DuenoId, correo, contrasena);
    }

    /// <summary>Un cliente HTTP ya autenticado como el Dueño del Negocio sembrado.</summary>
    public async Task<HttpClient> ClienteDelDueno(NegocioSembrado negocio)
    {
        var cliente = CreateClient();
        var respuesta = await cliente.PostAsJsonAsync("/sesiones", new { correo = negocio.Correo, contrasena = negocio.Contrasena });
        respuesta.EnsureSuccessStatusCode();
        var sesion = await respuesta.Content.ReadFromJsonAsync<SesionRespuesta>();
        cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sesion!.Token);
        return cliente;
    }
}

public sealed record NegocioSembrado(Guid NegocioId, Guid DuenoId, string Correo, string Contrasena);

public sealed record SesionRespuesta(string Token, Guid NegocioId, Guid UsuarioId, string Rol, string Nombre);
