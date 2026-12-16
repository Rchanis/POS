using System.Net;
using System.Net.Mail;
using Google.Apis.Auth;

namespace Pos.Api.Cuentas;

/// <summary>Manda correos (enlaces de recuperación, invitaciones, avisos de dispositivo nuevo).</summary>
public interface ICorreo
{
    Task Enviar(string para, string asunto, string texto);
}

/// <summary>Por SMTP, con la sección "Correo" de la configuración (Servidor, Puerto, Usuario, Contrasena, De).</summary>
public sealed class CorreoSmtp(IConfiguration configuracion) : ICorreo
{
    public async Task Enviar(string para, string asunto, string texto)
    {
        var seccion = configuracion.GetSection("Correo");
        using var cliente = new SmtpClient(seccion["Servidor"], int.TryParse(seccion["Puerto"], out var puerto) ? puerto : 587)
        {
            EnableSsl = true,
            Credentials = new NetworkCredential(seccion["Usuario"], seccion["Contrasena"]),
        };
        using var mensaje = new MailMessage(seccion["De"] ?? seccion["Usuario"]!, para, asunto, texto);
        await cliente.SendMailAsync(mensaje);
    }
}

/// <summary>Sin SMTP configurado (desarrollo): el correo queda en el registro del servidor.</summary>
public sealed class CorreoEnRegistro(ILogger<CorreoEnRegistro> registro) : ICorreo
{
    public Task Enviar(string para, string asunto, string texto)
    {
        registro.LogInformation("Correo para {Para}: {Asunto}\n{Texto}", para, asunto, texto);
        return Task.CompletedTask;
    }
}

/// <summary>Verifica el ID token de "Entrar con Google" y devuelve el correo, solo si Google lo verificó.</summary>
public interface IVerificadorGoogle
{
    bool Configurado { get; }

    Task<string?> CorreoVerificado(string idToken);
}

/// <summary>Con la librería de Google; la audiencia son los Client ID de la app en "Google:ClientIds" (separados por coma).</summary>
public sealed class VerificadorGoogle(IConfiguration configuracion) : IVerificadorGoogle
{
    private string[] ClientIds =>
        (configuracion["Google:ClientIds"] ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    public bool Configurado => ClientIds.Length > 0;

    public async Task<string?> CorreoVerificado(string idToken)
    {
        try
        {
            var datos = await GoogleJsonWebSignature.ValidateAsync(idToken, new GoogleJsonWebSignature.ValidationSettings { Audience = ClientIds });
            return datos.EmailVerified ? datos.Email : null;
        }
        catch (InvalidJwtException)
        {
            return null;
        }
    }
}
