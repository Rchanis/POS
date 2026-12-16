using System.Net.Http.Headers;
using System.Net.Http.Json;
using Google.Apis.Auth.OAuth2;
using Pos.Api.Repositorios;

namespace Pos.Api.Notificaciones;

/// <summary>Manda una notificación push a un dispositivo. En el MVP solo se usa para el Resumen diario.</summary>
public interface INotificaciones
{
    Task Enviar(string token, string titulo, string texto);
}

/// <summary>
/// Por Firebase Cloud Messaging (API HTTP v1). Usa "Fcm:ProyectoId" y "Fcm:Credenciales" (el JSON de una cuenta de servicio
/// con permiso de Firebase Messaging).
/// </summary>
public sealed class NotificacionesFcm(IConfiguration configuracion, ILogger<NotificacionesFcm> registro) : INotificaciones
{
    private static readonly HttpClient Http = new();
    private readonly Lazy<GoogleCredential> _credencial = new(() =>
        CredentialFactory.FromJson<ServiceAccountCredential>(configuracion["Fcm:Credenciales"]!).ToGoogleCredential()
            .CreateScoped("https://www.googleapis.com/auth/firebase.messaging"));

    public async Task Enviar(string token, string titulo, string texto)
    {
        var acceso = await _credencial.Value.UnderlyingCredential.GetAccessTokenForRequestAsync();
        using var pedido = new HttpRequestMessage(HttpMethod.Post,
            $"https://fcm.googleapis.com/v1/projects/{configuracion["Fcm:ProyectoId"]}/messages:send")
        {
            Content = JsonContent.Create(new { message = new { token, notification = new { title = titulo, body = texto } } }),
        };
        pedido.Headers.Authorization = new AuthenticationHeaderValue("Bearer", acceso);
        using var respuesta = await Http.SendAsync(pedido);
        if (!respuesta.IsSuccessStatusCode)
            registro.LogWarning("FCM rechazó la notificación ({Estado}): {Cuerpo}", respuesta.StatusCode, await respuesta.Content.ReadAsStringAsync());
    }
}

/// <summary>Sin FCM configurado (desarrollo): la notificación queda en el registro del servidor.</summary>
public sealed class NotificacionesEnRegistro(ILogger<NotificacionesEnRegistro> registro) : INotificaciones
{
    public Task Enviar(string token, string titulo, string texto)
    {
        registro.LogInformation("Notificación para {Token}: {Titulo}\n{Texto}", token, titulo, texto);
        return Task.CompletedTask;
    }
}

/// <summary>Un dispositivo donde entra un Dueño y recibe notificaciones. El token lo da FCM en el dispositivo.</summary>
public sealed record DispositivoDeNotificacion : IDocumento
{
    public required Guid Id { get; init; }
    public required Guid UsuarioId { get; init; }
    public required string Token { get; init; }
    public string? Plataforma { get; init; }
    public required DateTimeOffset Actualizado { get; init; }
}
