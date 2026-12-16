using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;
using Pos.Api.Cuentas;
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
    private readonly (string Clave, string Valor)[] _ajustes;

    /// <summary>Con <paramref name="ajustes"/> se cambian parámetros de la configuración (por ejemplo, los días de gracia).</summary>
    public ApiDePrueba(string @base, params (string Clave, string Valor)[] ajustes)
    {
        _ajustes = ajustes;
        _base = @base;
        _conexion = @base == Bases.Postgres ? Bases.NuevoEsquemaPostgres() : null;
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("Repositorios", _base);
        builder.UseSetting("Soporte:Clave", ClaveDeSoporte);
        // El envío del Resumen diario lo dispara cada prueba, no un temporizador.
        builder.UseSetting("ResumenDiario:Automatico", "false");
        builder.UseSetting("EstadoDePago:Automatico", "false");
        foreach (var (clave, valor) in _ajustes) builder.UseSetting(clave, valor);
        if (_conexion is not null) builder.UseSetting("ConnectionStrings:Pos", _conexion);
        builder.ConfigureServices(servicios =>
        {
            servicios.AddSingleton<ICorreo>(Correo);
            servicios.AddSingleton<IVerificadorGoogle>(new GoogleDePrueba());
            servicios.AddSingleton<TimeProvider>(Reloj);
            servicios.AddSingleton<Pos.Api.Notificaciones.INotificaciones>(Notificaciones);
        });
    }

    public const string ClaveDeSoporte = "clave-de-soporte-de-prueba";

    /// <summary>El reloj de la API: sigue la hora real hasta que una prueba lo fija.</summary>
    public RelojDePrueba Reloj { get; } = new();

    /// <summary>Los correos que mandó la API.</summary>
    public CorreoDePrueba Correo { get; } = new();

    /// <summary>Las notificaciones push que mandó la API.</summary>
    public NotificacionesDePrueba Notificaciones { get; } = new();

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

public static class AtajosDeLaApi
{
    public static async Task<DispositivoRespuesta> RegistrarDispositivo(this ApiDePrueba _, HttpClient dueno, NegocioSembrado negocio, string tipo)
    {
        var respuesta = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/dispositivos", new { tipo });
        respuesta.EnsureSuccessStatusCode();
        return (await respuesta.Content.ReadFromJsonAsync<DispositivoRespuesta>())!;
    }

    /// <summary>Un cliente HTTP autenticado como el dispositivo (Caja o Solo administrar).</summary>
    public static HttpClient ClienteDeLaCaja(this ApiDePrueba api, DispositivoRespuesta dispositivo)
    {
        var cliente = api.CreateClient();
        cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", dispositivo.Token);
        return cliente;
    }

    public static async Task<ProductoCreado> CrearProducto(
        this ApiDePrueba _, HttpClient dueno, NegocioSembrado negocio, string nombre, string unidadBase, decimal precio)
    {
        var respuesta = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", new { nombre, unidadBase, precio });
        respuesta.EnsureSuccessStatusCode();
        return (await respuesta.Content.ReadFromJsonAsync<ProductoCreado>())!;
    }
}

public static class AtajosDeLaCaja
{
    /// <summary>Un Negocio sembrado con su Dueño y una Caja registrada.</summary>
    public static async Task<(NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja)> NegocioConCaja(this ApiDePrueba api)
    {
        var sembrado = await api.SembrarNegocio();
        var dueno = await api.ClienteDelDueno(sembrado);
        var caja = await api.RegistrarDispositivo(dueno, sembrado, "Caja");
        return (new NegocioConCaja(sembrado, caja), dueno, api.ClienteDeLaCaja(caja));
    }

    /// <summary>Crea un Cajero con PIN y devuelve un cliente HTTP con la sesión que le da la Caja al entrar.</summary>
    public static async Task<HttpClient> SesionDeCajero(this ApiDePrueba api, NegocioConCaja negocio, string nombre, string pin)
    {
        var dueno = await api.ClienteDelDueno(negocio.Sembrado);
        var caja = api.ClienteDeLaCaja(negocio.Caja);
        var cajero = await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios", new { nombre, pin }))
            .Content.ReadFromJsonAsync<IdDeUsuario>();
        var entrada = await (await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/entrar", new { usuarioId = cajero!.Id, pin }))
            .Content.ReadFromJsonAsync<TokenDeEntrada>();
        var cliente = api.CreateClient();
        cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", entrada!.Token);
        return cliente;
    }

    private sealed record IdDeUsuario(Guid Id);

    private sealed record TokenDeEntrada(string Token);

    public static async Task<RespuestaSubida> Subir(this HttpClient caja, NegocioConCaja negocio, params object[] operaciones)
    {
        var respuesta = await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/subida", new { operaciones });
        respuesta.EnsureSuccessStatusCode();
        return (await respuesta.Content.ReadFromJsonAsync<RespuestaSubida>())!;
    }
}

public sealed record NegocioConCaja(NegocioSembrado Sembrado, DispositivoRespuesta Caja)
{
    public Guid NegocioId => Sembrado.NegocioId;
}

public sealed record Rechazo(Guid Id, string Motivo);

public sealed record Aviso(string Codigo, string Mensaje);

public sealed record RespuestaSubida(List<Guid> Aceptadas, List<Rechazo> Rechazadas, List<Aviso> Avisos);

public static class AtajosDeCatalogo
{
    /// <summary>Crea (sin id) o reemplaza (con id) un Producto con todos sus datos, y lo devuelve como lo guardó la API.</summary>
    public static async Task<Pos.Api.Tests.Api.ProductoCompleto> GuardarProductoCompleto(
        this ApiDePrueba _, HttpClient dueno, NegocioConCaja negocio, Guid? id, object producto)
    {
        var respuesta = id is null
            ? await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", producto)
            : await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/productos/{id}", producto);
        if (!respuesta.IsSuccessStatusCode) throw new InvalidOperationException(await respuesta.Content.ReadAsStringAsync());
        return (await respuesta.Content.ReadFromJsonAsync<Pos.Api.Tests.Api.ProductoCompleto>())!;
    }
}

public sealed record ProductoCreado(Guid Id, string Nombre, decimal? Precio);

public sealed record DispositivoRespuesta(Guid Id, string Tipo, string Nombre, string? Serie, string? Token);

public sealed record BajadaRespuesta(long Marca, BajadaNegocio Negocio, DispositivoRespuesta Dispositivo, List<ProductoCreado> Productos);

public sealed record BajadaNegocio(Guid Id, string Nombre, string Regimen);

public sealed record NegocioSembrado(Guid NegocioId, Guid DuenoId, string Correo, string Contrasena);

public sealed record SesionRespuesta(string Token, Guid NegocioId, Guid UsuarioId, string Rol, string Nombre);
