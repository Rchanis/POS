using System.Security.Cryptography;
using System.Text;
using Pos.Api.Cuentas;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Soporte;

public sealed record PedidoNegocioNuevo(string? Nombre, string? DuenoNombre, string? Correo, string? Telefono, string? Plan, string? Dpi,
    Regimen Regimen = Regimen.General);

public sealed record NegocioCreado(Guid NegocioId, Guid DuenoId);

public sealed record PedidoPago(DateOnly? PagadoHasta, decimal? Monto, string? Nota);

public sealed record PedidoTitular(Guid? UsuarioId);

public sealed record PedidoRecuperarCuenta(string? Dpi, string? Nit, string? CorreoNuevo);

public sealed record NegocioEnPanel(Guid Id, string Nombre, string? Plan, DateOnly? PagadoHasta, string? TitularNombre, string? TitularCorreo,
    string? TelefonoDueno);

/// <summary>
/// El panel interno: solo soporte, con su propia clave en <c>X-Clave-Soporte</c> (configuración <c>Soporte:Clave</c>).
/// Sin clave configurada, el panel queda cerrado.
/// </summary>
public static class RutasDeSoporte
{
    private static readonly TimeSpan DuracionPrimeraContrasena = TimeSpan.FromDays(3);

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        rutas.MapGet("/soporte/panel", () => Results.Content(PanelHtml.Contenido, "text/html; charset=utf-8"));

        var soporte = rutas.MapGroup("/soporte").AddEndpointFilter(async (contexto, siguiente) =>
        {
            var configuracion = contexto.HttpContext.RequestServices.GetRequiredService<IConfiguration>();
            var clave = configuracion["Soporte:Clave"];
            var enviada = contexto.HttpContext.Request.Headers["X-Clave-Soporte"].ToString();
            if (string.IsNullOrEmpty(clave) || !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(clave), Encoding.UTF8.GetBytes(enviada)))
                return Errores.Respuesta(StatusCodes.Status401Unauthorized, "sin_acceso", "Esto es solo para soporte.");
            return await siguiente(contexto);
        });

        soporte.MapGet("/negocios", async (IRepositorios repos) =>
        {
            var lista = new List<NegocioEnPanel>();
            foreach (var n in await repos.Negocios.Todos())
            {
                var titular = (await repos.Usuarios.Todos(n.Id)).FirstOrDefault(u => u.Titular);
                lista.Add(new NegocioEnPanel(n.Id, n.Nombre, n.Soporte.Plan, n.Soporte.PagadoHasta, titular?.Nombre, titular?.Correo, n.Soporte.TelefonoDueno));
            }
            return Results.Ok(lista);
        });

        // Crea el Negocio y su Dueño titular sin contraseña: le llega un enlace para ponerla.
        soporte.MapPost("/negocios", async (PedidoNegocioNuevo pedido, IRepositorios repos, ICorreo correo, IConfiguration configuracion, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre) || string.IsNullOrWhiteSpace(pedido.DuenoNombre) || string.IsNullOrWhiteSpace(pedido.Correo))
                return Errores.FaltanCampos(["nombre", "duenoNombre", "correo"]);
            var destino = pedido.Correo.Trim();
            if (await repos.Usuarios.BuscarPorCorreo(destino) is not null)
                return Errores.Respuesta(StatusCodes.Status409Conflict, "correo_repetido", "Ese correo ya tiene una cuenta.");
            var negocio = new Negocio(Guid.NewGuid(), pedido.Nombre.Trim(), pedido.Regimen)
            {
                Configuracion = new Configuracion { Guia = new GuiaDeInicio() },
                Soporte = new DatosDeSoporte
                {
                    Plan = Limpio(pedido.Plan), TelefonoDueno = Limpio(pedido.Telefono), DpiTitular = SoloDigitos(pedido.Dpi), CreadoEn = reloj.GetUtcNow(),
                },
            };
            await repos.Negocios.Crear(negocio);
            var dueno = new Usuario(Guid.NewGuid(), negocio.Id, pedido.DuenoNombre.Trim(), destino, null, Rol.Dueno) { Titular = true };
            await repos.Usuarios.Crear(dueno);
            await RutasDeCuentas.EnviarEnlaceDeContrasena(repos, correo, configuracion, reloj, dueno, destino, DuracionPrimeraContrasena,
                $"Bienvenido al POS de {negocio.Nombre}", "Para empezar, pon tu contraseña con este enlace (dura 3 días):",
                "Si no esperabas este correo, ignóralo.");
            return Results.Ok(new NegocioCreado(negocio.Id, dueno.Id));
        });

        soporte.MapPost("/negocios/{negocioId:guid}/pagos", async (Guid negocioId, PedidoPago pedido, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.PagadoHasta is not { } hasta) return Errores.FaltanCampos(["pagadoHasta"]);
            if (await repos.Negocios.Obtener(negocioId) is not { } negocio) return Errores.NoEncontrado("el Negocio");
            var pago = new PagoDelNegocio(hasta, pedido.Monto, Limpio(pedido.Nota), reloj.GetUtcNow());
            await repos.Negocios.Actualizar(negocio with
            {
                // Pagar en gracia o Solo consulta vuelve a normal con todo; los avisos empiezan de nuevo.
                Soporte = negocio.Soporte with { PagadoHasta = hasta, Pagos = [.. negocio.Soporte.Pagos, pago], AvisosDePago = [], DatosBorradosEn = null },
            });
            return Results.NoContent();
        });

        soporte.MapPut("/negocios/{negocioId:guid}/titular", async (Guid negocioId, PedidoTitular pedido, IRepositorios repos) =>
        {
            if (pedido.UsuarioId is not { } id) return Errores.FaltanCampos(["usuarioId"]);
            var usuarios = await repos.Usuarios.Todos(negocioId);
            if (usuarios.FirstOrDefault(u => u.Id == id) is not { Rol: Rol.Dueno, Activo: true } nuevo)
                return Errores.Invalido("no_es_dueno", "El titular tiene que ser un Dueño activo del Negocio.");
            foreach (var anterior in usuarios.Where(u => u.Titular && u.Id != id)) await repos.Usuarios.Actualizar(anterior with { Titular = false });
            await repos.Usuarios.Actualizar(nuevo with { Titular = true });
            return Results.NoContent();
        });

        // El Dueño perdió su correo: con DPI del titular y NIT del Negocio, se cambia el correo y le llega el enlace ahí.
        soporte.MapPost("/negocios/{negocioId:guid}/recuperar", async (Guid negocioId, PedidoRecuperarCuenta pedido, IRepositorios repos, ICorreo correo,
            IConfiguration configuracion, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.CorreoNuevo)) return Errores.FaltanCampos(["correoNuevo"]);
            if (await repos.Negocios.Obtener(negocioId) is not { } negocio) return Errores.NoEncontrado("el Negocio");
            var nit = negocio.DatosFiscales?.Nit is { } n ? SoloAlfanumerico(n) : null;
            if (negocio.Soporte.DpiTitular is null || SoloDigitos(pedido.Dpi) != negocio.Soporte.DpiTitular || nit is null || SoloAlfanumerico(pedido.Nit ?? "") != nit)
                return Errores.Invalido("no_coincide", "El DPI o el NIT no coinciden.");
            var destino = pedido.CorreoNuevo.Trim();
            if (await repos.Usuarios.BuscarPorCorreo(destino) is not null)
                return Errores.Respuesta(StatusCodes.Status409Conflict, "correo_repetido", "Ese correo ya tiene una cuenta.");
            if ((await repos.Usuarios.Todos(negocioId)).FirstOrDefault(u => u.Titular) is not { } titular) return Errores.NoEncontrado("el Dueño titular");
            titular = titular with { Correo = destino };
            await repos.Usuarios.Actualizar(titular);
            await RutasDeCuentas.EnviarEnlaceDeContrasena(repos, correo, configuracion, reloj, titular, destino, DuracionPrimeraContrasena,
                "Recuperamos tu cuenta del POS", "Soporte cambió el correo de tu cuenta. Pon una contraseña nueva con este enlace:",
                "Si no lo pediste, avísanos.");
            return Results.NoContent();
        });
    }

    private static string? Limpio(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();

    private static string? SoloDigitos(string? texto) => texto is null ? null : new string(texto.Where(char.IsAsciiDigit).ToArray()) is { Length: > 0 } d ? d : null;

    private static string SoloAlfanumerico(string texto) => new(texto.Where(char.IsAsciiLetterOrDigit).Select(char.ToUpperInvariant).ToArray());
}
