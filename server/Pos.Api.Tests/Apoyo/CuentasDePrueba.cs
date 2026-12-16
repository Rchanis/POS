using System.Collections.Concurrent;
using Pos.Api.Cuentas;

namespace Pos.Api.Tests.Apoyo;

/// <summary>Los correos que la API habría mandado, para leer enlaces y avisos en las pruebas.</summary>
public sealed class CorreoDePrueba : ICorreo
{
    public ConcurrentQueue<(string Para, string Asunto, string Texto)> Enviados { get; } = new();

    public Task Enviar(string para, string asunto, string texto)
    {
        Enviados.Enqueue((para, asunto, texto));
        return Task.CompletedTask;
    }

    public IEnumerable<(string Para, string Asunto, string Texto)> Para(string correo) =>
        Enviados.Where(c => string.Equals(c.Para, correo, StringComparison.OrdinalIgnoreCase));

    /// <summary>El token del último enlace "…token=XYZ" que se mandó a ese correo.</summary>
    public string UltimoToken(string correo)
    {
        var texto = Para(correo).Last().Texto;
        var inicio = texto.IndexOf("token=", StringComparison.Ordinal) + "token=".Length;
        var fin = texto.IndexOfAny([' ', '\n', '\r'], inicio);
        return Uri.UnescapeDataString(fin < 0 ? texto[inicio..] : texto[inicio..fin]);
    }
}

/// <summary>Google de mentira: "google:correo" es un ID token válido de ese correo verificado.</summary>
public sealed class GoogleDePrueba : IVerificadorGoogle
{
    public bool Configurado => true;

    public Task<string?> CorreoVerificado(string idToken) =>
        Task.FromResult(idToken.StartsWith("google:", StringComparison.Ordinal) ? idToken["google:".Length..] : null);
}

/// <summary>Las notificaciones push que mandó la API, por token de dispositivo.</summary>
public sealed class NotificacionesDePrueba : Pos.Api.Notificaciones.INotificaciones
{
    public ConcurrentQueue<(string Token, string Titulo, string Texto)> Enviadas { get; } = new();

    public Task Enviar(string token, string titulo, string texto)
    {
        Enviadas.Enqueue((token, titulo, texto));
        return Task.CompletedTask;
    }
}
