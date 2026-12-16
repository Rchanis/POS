using Pos.Api.Cuentas;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

public sealed record PedidoSesion(string Correo, string Contrasena, string? Instalacion = null);

public sealed record SesionAbierta(string Token, Guid NegocioId, Guid UsuarioId, string Rol, string Nombre);

public sealed record NegocioVista(
    Guid Id, string Nombre, Regimen Regimen, DatosFiscales? DatosFiscales, List<MetodoPago> MetodosPago, bool AltaRapidaAlVender,
    bool LimiteFiadoBloquea, int DiasAvisoDevolucion = 30, bool GuiaPendiente = false,
    EstadoDePago EstadoDePago = EstadoDePago.Normal, DateOnly? PagadoHasta = null, int? DiasParaSoloConsulta = null)
{
    public static NegocioVista De(Negocio n) =>
        new(n.Id, n.Nombre, n.Regimen, n.DatosFiscales, n.Configuracion.MetodosPago, n.Configuracion.AltaRapidaAlVender,
            n.Configuracion.LimiteFiadoBloquea, n.Configuracion.DiasAvisoDevolucion);
}

public sealed record PedidoAjustes(bool? AltaRapidaAlVender, bool? LimiteFiadoBloquea = null, int? DiasAvisoDevolucion = null);

public sealed record PedidoDatosFiscales(
    string? Nit, string? RazonSocial, string? NombreComercial, string? Establecimiento, string? Direccion,
    string? Regimen, string? FraseIsr, string? Logo);

public static class RutasDeSesion
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        rutas.MapPost("/sesiones", async (PedidoSesion pedido, IRepositorios repos, ICorreo correo, TimeProvider reloj) =>
        {
            var usuario = await repos.Usuarios.BuscarPorCorreo(pedido.Correo ?? "");
            if (usuario is null || !usuario.Activo || !Contrasenas.Verificar(pedido.Contrasena ?? "", usuario.HashContrasena))
                return Errores.Respuesta(StatusCodes.Status401Unauthorized, "credenciales_invalidas",
                    "El correo o la contraseña no son correctos.");
            return Results.Ok(await RutasDeCuentas.AbrirSesion(repos, correo, reloj, usuario, pedido.Instalacion));
        });

        rutas.GrupoDelNegocio().MapGet("", async (Guid negocioId, IRepositorios repos, EstadosDePago estados) =>
        {
            var negocio = await repos.Negocios.Obtener(negocioId);
            return negocio is null ? Errores.NoEncontrado("el Negocio") : Results.Ok(estados.Vista(negocio));
        });

        rutas.GrupoDelNegocio().MapPut("/ajustes", async (Guid negocioId, PedidoAjustes pedido, IRepositorios repos) =>
        {
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(negocio with
            {
                Configuracion = negocio.Configuracion with
                {
                    AltaRapidaAlVender = pedido.AltaRapidaAlVender ?? negocio.Configuracion.AltaRapidaAlVender,
                    LimiteFiadoBloquea = pedido.LimiteFiadoBloquea ?? negocio.Configuracion.LimiteFiadoBloquea,
                    DiasAvisoDevolucion = pedido.DiasAvisoDevolucion is > 0 ? pedido.DiasAvisoDevolucion.Value : negocio.Configuracion.DiasAvisoDevolucion,
                },
            });
            return Results.NoContent();
        }).SoloDueno();

        rutas.GrupoDelNegocio().MapPut("/metodos-pago", async (Guid negocioId, List<MetodoPago> metodos, IRepositorios repos) =>
        {
            if (metodos.Any(m => string.IsNullOrWhiteSpace(m.Nombre)) ||
                metodos.Select(m => m.Nombre.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).Count() != metodos.Count)
                return Errores.Invalido("metodos_invalidos", "Cada método de pago necesita un nombre distinto.");
            if (!metodos.Any(m => m.Nombre == Configuracion.Efectivo && m.Encendido))
                return Errores.Invalido("efectivo_obligatorio", "El Efectivo siempre está encendido.");
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            negocio = negocio with
            {
                Configuracion = negocio.Configuracion with { MetodosPago = metodos.Select(m => m with { Nombre = m.Nombre.Trim() }).ToList() },
            };
            await repos.Negocios.Actualizar(negocio);
            return Results.Ok(negocio.Configuracion.MetodosPago);
        }).SoloDueno();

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
