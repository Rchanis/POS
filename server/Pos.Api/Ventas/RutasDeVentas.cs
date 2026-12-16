using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Ventas;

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
            return Results.Ok(http.SesionActual().Rol == Rol.Dueno
                ? venta
                : venta with { Lineas = venta.Lineas.Select(l => l with { Costo = null }).ToList() });
        });

        rutas.GrupoDelNegocio().MapGet("/turnos", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Turnos.Todos(negocioId)).OrderByDescending(t => t.AbiertoEn)))
            .SoloDueno();
    }
}
