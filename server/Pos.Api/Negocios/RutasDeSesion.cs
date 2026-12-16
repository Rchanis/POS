using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

public sealed record PedidoSesion(string Correo, string Contrasena);

public sealed record SesionAbierta(string Token, Guid NegocioId, Guid UsuarioId, string Rol, string Nombre);

public sealed record NegocioVista(Guid Id, string Nombre, Regimen Regimen)
{
    public static NegocioVista De(Negocio n) => new(n.Id, n.Nombre, n.Regimen);
}

public static class RutasDeSesion
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        rutas.MapPost("/sesiones", async (PedidoSesion pedido, IRepositorios repos) =>
        {
            var usuario = await repos.Usuarios.BuscarPorCorreo(pedido.Correo ?? "");
            if (usuario is null || !Contrasenas.Verificar(pedido.Contrasena ?? "", usuario.HashContrasena))
                return Errores.Respuesta(StatusCodes.Status401Unauthorized, "credenciales_invalidas",
                    "El correo o la contraseña no son correctos.");
            var sesion = new Sesion(Contrasenas.NuevoToken(), usuario.Id, usuario.NegocioId, usuario.Rol);
            await repos.Sesiones.Crear(sesion);
            return Results.Ok(new SesionAbierta(sesion.Token, usuario.NegocioId, usuario.Id, usuario.Rol.ToString(), usuario.Nombre));
        });

        rutas.GrupoDelNegocio().MapGet("", async (Guid negocioId, IRepositorios repos) =>
        {
            var negocio = await repos.Negocios.Obtener(negocioId);
            return negocio is null ? Errores.NoEncontrado("el Negocio") : Results.Ok(NegocioVista.De(negocio));
        });
    }
}
