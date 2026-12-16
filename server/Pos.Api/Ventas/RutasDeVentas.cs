using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Ventas;

public sealed record PedidoAnulacion(string? Motivo, Guid? AutorizadoPor);

public sealed record VentaResumen(Guid Id, string Numero, DateTimeOffset FechaHora, decimal Total, string Estado);

/// <summary>Las Ventas que subieron las Cajas, para el Dueño.</summary>
public static class RutasDeVentas
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var ventas = rutas.GrupoDelNegocio().MapGroup("/ventas");

        ventas.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Ventas.Todos(negocioId))
                .OrderByDescending(v => v.FechaHora)
                .Select(v => new VentaResumen(v.Id, v.Numero, v.FechaHora, v.Total, v.Estado))))
            .SoloDueno();

        ventas.MapGet("/{ventaId:guid}", async (Guid negocioId, Guid ventaId, IRepositorios repos) =>
            await repos.Ventas.Obtener(negocioId, ventaId) is { } venta ? Results.Ok(venta) : Errores.NoEncontrado("la Venta"))
            .SoloDueno();

        // El Cajero encuentra otras Ventas solo por número (o escaneando el Ticket), sin Costo.
        ventas.MapGet("/numero/{numero}", async (Guid negocioId, string numero, HttpContext http, IRepositorios repos) =>
        {
            var venta = (await repos.Ventas.Todos(negocioId)).FirstOrDefault(v => v.Numero == numero);
            if (venta is null) return Errores.NoEncontrado("la Venta");
            return Results.Ok(SinCostoSiEsCajero(http, venta));
        });

        // Las Ventas de un Cliente, de la más nueva a la más vieja, para encontrar la que se anula o devuelve.
        ventas.MapGet("/cliente/{clienteId:guid}", async (Guid negocioId, Guid clienteId, HttpContext http, IRepositorios repos) =>
            Results.Ok((await repos.Ventas.Todos(negocioId))
                .Where(v => v.ClienteId == clienteId)
                .OrderByDescending(v => v.FechaHora)
                .Take(50)
                .Select(v => SinCostoSiEsCajero(http, v))));

        // Anulación: la Venta entera, con conexión, con motivo y Autorización del Dueño, mientras su Turno siga abierto.
        ventas.MapPost("/{ventaId:guid}/anular", async (Guid negocioId, Guid ventaId, PedidoAnulacion pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Motivo) || pedido.AutorizadoPor is not { } autorizadoPor)
                return Errores.FaltanCampos(["motivo", "autorizadoPor"]);
            var sesion = http.SesionActual();
            if (await repos.Usuarios.Obtener(autorizadoPor) is not { Rol: Rol.Dueno, Activo: true } dueno || dueno.NegocioId != negocioId)
                return Errores.Respuesta(StatusCodes.Status403Forbidden, "sin_autorizacion", "La Anulación la autoriza un Dueño.");
            // Si la Venta no está es que todavía no subió desde la Caja.
            if (await repos.Ventas.Obtener(negocioId, ventaId) is not { } venta) return Errores.NoEncontrado("la Venta");
            if (venta.Estado == "anulada") return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_anulada", "La Venta ya está anulada.");
            if (await repos.Turnos.Obtener(negocioId, venta.TurnoId) is not { Corte: null })
                return Errores.Respuesta(StatusCodes.Status409Conflict, "turno_cerrado", "El Turno de la Venta ya tiene su Corte de caja.");
            if (venta.Pagos.Any(p => p.Metodo == Configuracion.Fiado))
                return Errores.Respuesta(StatusCodes.Status409Conflict, "venta_fiada", "Una Venta al Fiado todavía no se puede anular.");
            var pidio = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var ahora = reloj.GetUtcNow();
            venta = venta with
            {
                Estado = "anulada",
                Anulacion = new Anulacion(pedido.Motivo.Trim(), sesion.UsuarioId, pidio?.Nombre ?? "", dueno.Id, dueno.Nombre, ahora),
            };
            await repos.Ventas.Guardar(negocioId, venta);
            await Regresos.RegresarAExistencias(repos, negocioId, venta, venta.Lineas.Select(l => (l, l.Cantidad)),
                "anulacion", venta.Id, sesion.UsuarioId, pidio?.Nombre ?? "", ahora);
            return Results.Ok(SinCostoSiEsCajero(http, venta));
        });

        rutas.GrupoDelNegocio().MapGet("/turnos", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Turnos.Todos(negocioId)).OrderByDescending(t => t.AbiertoEn)))
            .SoloDueno();
    }

    private static Venta SinCostoSiEsCajero(HttpContext http, Venta venta) =>
        http.SesionActual().Rol == Rol.Dueno ? venta : venta with { Lineas = venta.Lineas.Select(l => l with { Costo = null }).ToList() };
}
