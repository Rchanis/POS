using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

public sealed record PedidoSesion(string Correo, string Contrasena);

public sealed record SesionAbierta(string Token, Guid NegocioId, Guid UsuarioId, string Rol, string Nombre);

public sealed record NegocioVista(Guid Id, string Nombre, Regimen Regimen, DatosFiscales? DatosFiscales)
{
    public static NegocioVista De(Negocio n) => new(n.Id, n.Nombre, n.Regimen, n.DatosFiscales);
}

public sealed record PedidoDatosFiscales(
    string? Nit, string? RazonSocial, string? NombreComercial, string? Establecimiento, string? Direccion,
    string? Regimen, string? FraseIsr, string? Logo);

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

        // Cambiar el Régimen aplica solo a las Ventas desde ese momento: cada Venta guarda su copia.
        rutas.GrupoDelNegocio().MapPut("/datos-fiscales", async (Guid negocioId, PedidoDatosFiscales pedido, IRepositorios repos) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Regimen)) return Errores.FaltanCampos(["regimen"]);
            if (!Enum.TryParse<Regimen>(pedido.Regimen, out var regimen) || !Enum.IsDefined(regimen))
                return Errores.Invalido("regimen_invalido", "El Régimen debe ser General o Pequeño Contribuyente.");
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            static string? Limpio(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();
            negocio = negocio with
            {
                Regimen = regimen,
                DatosFiscales = new DatosFiscales(Limpio(pedido.Nit), Limpio(pedido.RazonSocial), Limpio(pedido.NombreComercial),
                    Limpio(pedido.Establecimiento), Limpio(pedido.Direccion), Limpio(pedido.FraseIsr), Limpio(pedido.Logo)),
            };
            await repos.Negocios.Actualizar(negocio);
            return Results.Ok(NegocioVista.De(negocio));
        }).SoloDueno();
    }
}
