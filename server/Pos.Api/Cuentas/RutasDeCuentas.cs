using System.Security.Cryptography;
using System.Text;
using Pos.Api.Caja;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Negocios;
using Pos.Api.Repositorios;

namespace Pos.Api.Cuentas;

public sealed record PedidoGoogle(string? IdToken, string? Instalacion);

public sealed record PedidoRecuperar(string? Correo);

public sealed record PedidoRestablecer(string? Token, string? Contrasena);

public sealed record PedidoInvitacion(string? Nombre, string? Correo, string? Telefono);

public sealed record PedidoAceptarInvitacion(string? Token, string? Nombre, string? Correo, string? Contrasena);

public sealed record InvitacionCreada(Guid Id, string Enlace);

/// <summary>
/// La cuenta del Dueño: entrar con Google, recuperar la contraseña, invitar a otro Dueño y avisar de dispositivos nuevos.
/// Los enlaces llevan un token "negocio.documento.secreto" (como el de los dispositivos); se guarda solo el hash.
/// </summary>
public static class RutasDeCuentas
{
    private const int LargoMinimoContrasena = 8;
    private static readonly TimeSpan DuracionRecuperacion = TimeSpan.FromHours(1);
    private static readonly TimeSpan DuracionInvitacion = TimeSpan.FromDays(7);

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        rutas.MapPost("/sesiones/google", async (PedidoGoogle pedido, IVerificadorGoogle google, IRepositorios repos, ICorreo correo,
            IConfiguration configuracion, TimeProvider reloj) =>
        {
            if (!google.Configurado)
                return Errores.Respuesta(StatusCodes.Status501NotImplemented, "google_no_configurado", "Entrar con Google no está configurado.");
            var verificado = string.IsNullOrWhiteSpace(pedido.IdToken) ? null : await google.CorreoVerificado(pedido.IdToken);
            var usuario = verificado is null ? null : await repos.Usuarios.BuscarPorCorreo(verificado);
            if (usuario is not { Activo: true })
                return Errores.Respuesta(StatusCodes.Status401Unauthorized, "credenciales_invalidas", "Esa cuenta de Google no tiene un Negocio.");
            return Results.Ok(await AbrirSesion(repos, correo, reloj, usuario, pedido.Instalacion));
        });

        rutas.MapPost("/sesiones/recuperar", async (PedidoRecuperar pedido, IRepositorios repos, ICorreo correo, IConfiguration configuracion,
            TimeProvider reloj) =>
        {
            // Siempre la misma respuesta: no delata qué correos tienen cuenta.
            var usuario = string.IsNullOrWhiteSpace(pedido.Correo) ? null : await repos.Usuarios.BuscarPorCorreo(pedido.Correo.Trim());
            if (usuario is { Activo: true, Correo: { } destino })
                await EnviarEnlaceDeContrasena(repos, correo, configuracion, reloj, usuario, destino, DuracionRecuperacion,
                    "Recupera tu contraseña del POS", "Para poner una contraseña nueva abre este enlace (dura una hora):",
                    "Si no lo pediste, ignora este correo.");
            return Results.Accepted();
        });

        rutas.MapPost("/sesiones/restablecer", async (PedidoRestablecer pedido, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Contrasena is not { Length: >= LargoMinimoContrasena })
                return Errores.Invalido("contrasena_corta", $"La contraseña necesita al menos {LargoMinimoContrasena} caracteres.");
            if (pedido.Token is null || !TokensDeDispositivo.Leer(pedido.Token, out var negocioId, out var id, out var secreto)
                || await repos.Recuperaciones.Obtener(negocioId, id) is not { Usada: false } recuperacion
                || recuperacion.ExpiraEn < reloj.GetUtcNow() || !TokensDeDispositivo.Verificar(secreto, recuperacion.HashSecreto)
                || await repos.Usuarios.Obtener(recuperacion.UsuarioId) is not { Activo: true } usuario)
                return EnlaceInvalido();
            await repos.Recuperaciones.Guardar(negocioId, recuperacion with { Usada = true });
            await repos.Usuarios.Actualizar(usuario with { HashContrasena = Contrasenas.Hash(pedido.Contrasena) });
            return Results.NoContent();
        });

        rutas.GrupoDelNegocio().MapPost("/invitaciones", async (Guid negocioId, PedidoInvitacion pedido, HttpContext http,
            IRepositorios repos, ICorreo correo, IConfiguration configuracion, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre) || (string.IsNullOrWhiteSpace(pedido.Correo) && string.IsNullOrWhiteSpace(pedido.Telefono)))
                return Errores.FaltanCampos(["nombre", "correo o telefono"]);
            var id = Guid.NewGuid();
            var (token, hash) = TokensDeDispositivo.Nuevo(negocioId, id);
            var invitacion = new Invitacion
            {
                Id = id, Nombre = pedido.Nombre.Trim(), Correo = pedido.Correo?.Trim(), Telefono = pedido.Telefono?.Trim(),
                HashSecreto = hash, InvitadoPor = http.SesionActual().UsuarioId, ExpiraEn = reloj.GetUtcNow() + DuracionInvitacion,
            };
            await repos.Invitaciones.Guardar(negocioId, invitacion);
            var enlace = Enlace(configuracion, "invitacion", token);
            if (!string.IsNullOrWhiteSpace(invitacion.Correo))
            {
                var negocio = await repos.Negocios.Obtener(negocioId);
                await correo.Enviar(invitacion.Correo, $"Te invitaron a {negocio?.Nombre} en el POS",
                    $"Hola {invitacion.Nombre}:\n\nTe invitaron como Dueño de {negocio?.Nombre}. Para entrar con tu propia cuenta abre:\n" +
                    $"{enlace}\n\nEl enlace dura 7 días.");
            }
            // Por teléfono, la app comparte el enlace (WhatsApp, SMS…).
            return Results.Created($"/negocios/{negocioId}/invitaciones/{id}", new InvitacionCreada(id, enlace));
        }).SoloDueno();

        rutas.MapPost("/invitaciones/aceptar", async (PedidoAceptarInvitacion pedido, IRepositorios repos, ICorreo correo, TimeProvider reloj) =>
        {
            if (pedido.Token is null || !TokensDeDispositivo.Leer(pedido.Token, out var negocioId, out var id, out var secreto)
                || await repos.Invitaciones.Obtener(negocioId, id) is not { AceptadaPor: null } invitacion
                || invitacion.ExpiraEn < reloj.GetUtcNow() || !TokensDeDispositivo.Verificar(secreto, invitacion.HashSecreto))
                return EnlaceInvalido();
            var direccion = (invitacion.Correo ?? pedido.Correo)?.Trim();
            if (string.IsNullOrWhiteSpace(direccion)) return Errores.FaltanCampos(["correo"]);
            if (pedido.Contrasena is not { Length: >= LargoMinimoContrasena })
                return Errores.Invalido("contrasena_corta", $"La contraseña necesita al menos {LargoMinimoContrasena} caracteres.");
            if (await repos.Usuarios.BuscarPorCorreo(direccion) is not null)
                return Errores.Invalido("correo_en_uso", "Ese correo ya tiene una cuenta.");
            var dueno = new Usuario(Guid.NewGuid(), negocioId, string.IsNullOrWhiteSpace(pedido.Nombre) ? invitacion.Nombre : pedido.Nombre.Trim(),
                direccion, Contrasenas.Hash(pedido.Contrasena), Rol.Dueno);
            await repos.Usuarios.Crear(dueno);
            await repos.Invitaciones.Guardar(negocioId, invitacion with { AceptadaPor = dueno.Id });
            return Results.Ok(await AbrirSesion(repos, correo, reloj, dueno, null));
        });
    }

    /// <summary>
    /// Abre una sesión. Si un Dueño entra desde una instalación de la app que no conocíamos, se le avisa por correo.
    /// </summary>
    public static async Task<SesionAbierta> AbrirSesion(IRepositorios repos, ICorreo correo, TimeProvider reloj, Usuario usuario, string? instalacion)
    {
        var sesion = new Sesion(Contrasenas.NuevoToken(), usuario.Id, usuario.NegocioId, usuario.Rol);
        await repos.Sesiones.Crear(sesion);
        if (usuario is { Rol: Rol.Dueno, Correo: { } destino } && !string.IsNullOrWhiteSpace(instalacion))
        {
            var id = IdDeAcceso(usuario.Id, instalacion);
            if (await repos.AccesosDeDueno.Obtener(usuario.NegocioId, id) is null)
            {
                await repos.AccesosDeDueno.Guardar(usuario.NegocioId,
                    new AccesoDeDueno { Id = id, UsuarioId = usuario.Id, Instalacion = instalacion, PrimeraVez = reloj.GetUtcNow() });
                await correo.Enviar(destino, "Un dispositivo nuevo entró como Dueño",
                    $"Hola {usuario.Nombre}:\n\nAlguien entró a tu Negocio como Dueño desde un dispositivo nuevo " +
                    $"({reloj.GetUtcNow().ToOffset(TimeSpan.FromHours(-6)):dd/MM/yyyy HH:mm}). Si no fuiste tú, cambia tu contraseña.");
            }
        }
        return new SesionAbierta(sesion.Token, usuario.NegocioId, usuario.Id, usuario.Rol.ToString(), usuario.Nombre);
    }

    /// <summary>Un id fijo por Usuario e instalación, para encontrar el acceso sin recorrer la colección.</summary>
    private static Guid IdDeAcceso(Guid usuarioId, string instalacion) =>
        new(MD5.HashData(Encoding.UTF8.GetBytes($"{usuarioId:N}:{instalacion}")));

    /// <summary>Manda a <paramref name="destino"/> un enlace de un solo uso para poner contraseña.</summary>
    public static async Task EnviarEnlaceDeContrasena(IRepositorios repos, ICorreo correo, IConfiguration configuracion, TimeProvider reloj,
        Usuario usuario, string destino, TimeSpan duracion, string asunto, string antes, string despues)
    {
        var id = Guid.NewGuid();
        var (token, hash) = TokensDeDispositivo.Nuevo(usuario.NegocioId, id);
        await repos.Recuperaciones.Guardar(usuario.NegocioId, new Recuperacion
        {
            Id = id, UsuarioId = usuario.Id, HashSecreto = hash, ExpiraEn = reloj.GetUtcNow() + duracion,
        });
        await correo.Enviar(destino, asunto, $"Hola {usuario.Nombre}:\n\n{antes}\n{Enlace(configuracion, "restablecer", token)}\n\n{despues}");
    }

    private static string Enlace(IConfiguration configuracion, string accion, string token) =>
        $"{(configuracion["App:Url"] ?? "pos://app").TrimEnd('/')}/{accion}?token={Uri.EscapeDataString(token)}";

    private static IResult EnlaceInvalido() =>
        Errores.Invalido("enlace_invalido", "El enlace ya no sirve: venció o ya se usó. Pide uno nuevo.");
}
