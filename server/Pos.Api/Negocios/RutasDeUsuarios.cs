using System.Text.RegularExpressions;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

public sealed record PedidoCajero(string? Nombre, string? Pin);

public sealed record PedidoPin(string? Pin);

public sealed record PedidoEntrarCaja(Guid? UsuarioId, string? Pin);

public sealed record PedidoCambiarPin(string? PinActual, string? PinNuevo);

public sealed record PedidoActivo(bool? Activo);

/// <summary>Quien entró en la Caja, con una sesión suya para lo que pide conexión (Entradas, buscar Ventas…).</summary>
public sealed record EntradaEnCaja(Guid Id, string Nombre, Rol Rol, string Token);

/// <summary>Lo que el Dueño ve de cada Usuario: nunca el PIN ni su hash.</summary>
public sealed record UsuarioVista(Guid Id, string Nombre, Rol Rol, bool TienePin, bool Activo, bool Titular)
{
    public static UsuarioVista De(Usuario u) => new(u.Id, u.Nombre, u.Rol, u.HashPin is not null, u.Activo, u.Titular);
}

/// <summary>Lo que baja a la Caja para que cada Usuario entre con su PIN sin conexión.</summary>
public sealed record UsuarioDeCaja(Guid Id, string Nombre, Rol Rol, string HashPin);

/// <summary>Cajeros con PIN, el PIN del Dueño y la entrada a la Caja.</summary>
public static partial class RutasDeUsuarios
{
    [GeneratedRegex(@"^\d{4}$")]
    private static partial Regex CuatroDigitos();

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var usuarios = rutas.GrupoDelNegocio().MapGroup("/usuarios");

        usuarios.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Usuarios.Todos(negocioId)).Select(UsuarioVista.De))).SoloDueno();

        usuarios.MapPost("", async (Guid negocioId, PedidoCajero pedido, IRepositorios repos) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre) || pedido.Pin is null) return Errores.FaltanCampos(["nombre", "pin"]);
            if (await ValidarPin(repos, negocioId, pedido.Pin, null) is { } error) return error;
            var cajero = new Usuario(Guid.NewGuid(), negocioId, pedido.Nombre.Trim(), null, null, Rol.Cajero)
            {
                HashPin = Contrasenas.HashPin(pedido.Pin),
            };
            await repos.Usuarios.Crear(cajero);
            return Results.Created($"/negocios/{negocioId}/usuarios/{cajero.Id}", UsuarioVista.De(cajero));
        }).SoloDueno();

        // El Dueño pone su propio PIN (en la Guía de inicio o después).
        usuarios.MapPut("/yo/pin", async (Guid negocioId, PedidoPin pedido, HttpContext http, IRepositorios repos) =>
        {
            var usuario = await repos.Usuarios.Obtener(http.SesionActual().UsuarioId);
            if (usuario is null) return Errores.NoEncontrado("el Usuario");
            if (pedido.Pin is null) return Errores.FaltanCampos(["pin"]);
            if (await ValidarPin(repos, negocioId, pedido.Pin, usuario.Id) is { } error) return error;
            await repos.Usuarios.Actualizar(usuario with { HashPin = Contrasenas.HashPin(pedido.Pin) });
            return Results.NoContent();
        });

        // Desactivar no borra: lo que hizo queda a su nombre. Sus sesiones dejan de valer.
        // Al Dueño titular nadie lo desactiva, así que siempre queda al menos un Dueño activo.
        usuarios.MapPut("/{usuarioId:guid}/activo", async (Guid negocioId, Guid usuarioId, PedidoActivo pedido, IRepositorios repos) =>
        {
            if (pedido.Activo is not { } activo) return Errores.FaltanCampos(["activo"]);
            if (await repos.Usuarios.Obtener(usuarioId) is not { } usuario || usuario.NegocioId != negocioId)
                return Errores.NoEncontrado("el Usuario");
            if (usuario.Titular && !activo) return Errores.Invalido("dueno_titular", "Al Dueño titular no se le puede desactivar.");
            await repos.Usuarios.Actualizar(usuario with { Activo = activo });
            return Results.NoContent();
        }).SoloDueno();

        // Reiniciar el PIN de un Cajero que lo olvidó.
        usuarios.MapPut("/{usuarioId:guid}/pin", async (Guid negocioId, Guid usuarioId, PedidoPin pedido, IRepositorios repos) =>
        {
            if (pedido.Pin is null) return Errores.FaltanCampos(["pin"]);
            if (await CajeroDelNegocio(repos, negocioId, usuarioId) is not { } cajero) return Errores.NoEncontrado("el Cajero");
            if (await ValidarPin(repos, negocioId, pedido.Pin, cajero.Id) is { } error) return error;
            await repos.Usuarios.Actualizar(cajero with { HashPin = Contrasenas.HashPin(pedido.Pin) });
            return Results.NoContent();
        }).SoloDueno();

        var caja = rutas.GrupoDeLaCaja();

        // El primer inicio de un Usuario en una Caja lo verifica el servidor; después la Caja lo verifica sola.
        caja.MapPost("/entrar", async (Guid negocioId, PedidoEntrarCaja pedido, IRepositorios repos) =>
        {
            var usuario = await UsuarioConPin(repos, negocioId, pedido.UsuarioId, pedido.Pin);
            if (usuario is null) return PinIncorrecto();
            var sesion = new Sesion(Contrasenas.NuevoToken(), usuario.Id, negocioId, usuario.Rol);
            await repos.Sesiones.Crear(sesion);
            return Results.Ok(new EntradaEnCaja(usuario.Id, usuario.Nombre, usuario.Rol, sesion.Token));
        });

        caja.MapPut("/usuarios/{usuarioId:guid}/pin", async (Guid negocioId, Guid usuarioId, PedidoCambiarPin pedido, IRepositorios repos) =>
        {
            var usuario = await UsuarioConPin(repos, negocioId, usuarioId, pedido.PinActual);
            if (usuario is null) return PinIncorrecto();
            if (pedido.PinNuevo is null) return Errores.FaltanCampos(["pinNuevo"]);
            if (await ValidarPin(repos, negocioId, pedido.PinNuevo, usuario.Id) is { } error) return error;
            await repos.Usuarios.Actualizar(usuario with { HashPin = Contrasenas.HashPin(pedido.PinNuevo) });
            return Results.NoContent();
        });
    }

    /// <summary>Los Usuarios activos con PIN, para la bajada de la Caja.</summary>
    public static async Task<List<UsuarioDeCaja>> ParaLaCaja(IRepositorios repos, Guid negocioId) =>
        (await repos.Usuarios.Todos(negocioId))
            .Where(u => u is { Activo: true, HashPin: not null })
            .Select(u => new UsuarioDeCaja(u.Id, u.Nombre, u.Rol, u.HashPin!))
            .ToList();

    private static async Task<Usuario?> CajeroDelNegocio(IRepositorios repos, Guid negocioId, Guid usuarioId) =>
        await repos.Usuarios.Obtener(usuarioId) is { Rol: Rol.Cajero } u && u.NegocioId == negocioId ? u : null;

    private static async Task<Usuario?> UsuarioConPin(IRepositorios repos, Guid negocioId, Guid? usuarioId, string? pin)
    {
        if (usuarioId is not { } id || pin is null) return null;
        var usuario = await repos.Usuarios.Obtener(id);
        return usuario is { Activo: true } && usuario.NegocioId == negocioId && Contrasenas.Verificar(pin, usuario.HashPin) ? usuario : null;
    }

    /// <summary>4 dígitos y que ningún otro Usuario del Negocio lo tenga: el PIN identifica a la persona.</summary>
    private static async Task<IResult?> ValidarPin(IRepositorios repos, Guid negocioId, string pin, Guid? propio)
    {
        if (!CuatroDigitos().IsMatch(pin)) return Errores.Invalido("pin_invalido", "El PIN debe tener 4 dígitos.");
        foreach (var otro in await repos.Usuarios.Todos(negocioId))
        {
            if (otro.Id != propio && otro.Activo && Contrasenas.Verificar(pin, otro.HashPin))
                return Errores.Invalido("pin_repetido", "Ese PIN ya lo usa otro Usuario del Negocio.");
        }
        return null;
    }

    private static IResult PinIncorrecto() =>
        Errores.Respuesta(StatusCodes.Status401Unauthorized, "pin_incorrecto", "El PIN no es correcto.");
}
