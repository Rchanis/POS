using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Inventario;

public sealed record PedidoProgramacion(string? Frecuencia, DateOnly? Desde, PedidoConteo? Seleccion);

/// <summary>Una tarjeta de Conteo en el inicio de la Caja: vence hoy o ya está "atrasado". Nunca se acumulan.</summary>
public sealed record ConteoPendiente(Guid ProgramacionId, string Frecuencia, DateOnly Vence, bool Atrasado);

/// <summary>Conteos que el Dueño pide o programa (una vez, cada semana o cada mes). Sin notificación push.</summary>
public static class RutasDeProgramaciones
{
    private static readonly TimeSpan Guatemala = TimeSpan.FromHours(-6);

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var programaciones = rutas.GrupoDelNegocio().MapGroup("/conteos/programaciones");

        programaciones.MapPost("", async (Guid negocioId, PedidoProgramacion pedido, HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Frecuencia is not ("una" or "semanal" or "mensual") || pedido.Seleccion is null)
                return Errores.FaltanCampos(["frecuencia", "seleccion"]);
            var programacion = new ProgramacionDeConteo
            {
                Id = Guid.NewGuid(), Frecuencia = pedido.Frecuencia, Proxima = pedido.Desde ?? Hoy(reloj),
                Seleccion = pedido.Seleccion, CreadaPor = http.SesionActual().UsuarioId,
            };
            await repos.Programaciones.Guardar(negocioId, programacion);
            return Results.Ok(programacion);
        }).SoloDueno();

        programaciones.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Programaciones.Todos(negocioId)).Where(p => p.Activa))).SoloDueno();

        programaciones.MapDelete("/{programacionId:guid}", async (Guid negocioId, Guid programacionId, IRepositorios repos) =>
        {
            if (await repos.Programaciones.Obtener(negocioId, programacionId) is not { } programacion) return Errores.NoEncontrado("la Programación");
            await repos.Programaciones.Guardar(negocioId, programacion with { Activa = false });
            return Results.NoContent();
        }).SoloDueno();

        // Empezar el Conteo de la tarjeta: la siguiente toca en el próximo periodo que no haya pasado.
        programaciones.MapPost("/{programacionId:guid}/empezar", async (Guid negocioId, Guid programacionId, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Programaciones.Obtener(negocioId, programacionId) is not { Activa: true } programacion)
                return Errores.NoEncontrado("la Programación");
            var hoy = Hoy(reloj);
            if (programacion.Proxima > hoy) return Errores.Respuesta(StatusCodes.Status409Conflict, "todavia_no", "Este Conteo todavía no toca.");
            var conteo = await RutasDeConteos.Crear(repos, negocioId, programacion.Seleccion, http.SesionActual().UsuarioId, reloj.GetUtcNow(), programacion.Id);
            if (conteo is null || conteo.Lineas.Count == 0) return Errores.Invalido("sin_productos", "Ninguno de esos Productos lleva Existencias.");
            await repos.Programaciones.Guardar(negocioId, Avanzar(programacion, hoy));
            return Results.Ok(await RutasDeConteos.VistaDe(repos, negocioId, http, conteo));
        });

        rutas.GrupoDelNegocio().MapGet("/conteos/pendientes", async (Guid negocioId, IRepositorios repos, TimeProvider reloj) =>
        {
            var hoy = Hoy(reloj);
            return Results.Ok((await repos.Programaciones.Todos(negocioId))
                .Where(p => p.Activa && p.Proxima <= hoy)
                .Select(p => new ConteoPendiente(p.Id, p.Frecuencia, p.Proxima, p.Proxima < hoy)));
        });
    }

    private static DateOnly Hoy(TimeProvider reloj) => DateOnly.FromDateTime(reloj.GetUtcNow().ToOffset(Guatemala).DateTime);

    private static ProgramacionDeConteo Avanzar(ProgramacionDeConteo programacion, DateOnly hoy)
    {
        if (programacion.Frecuencia == "una") return programacion with { Activa = false };
        var siguiente = programacion.Proxima;
        while (siguiente <= hoy)
            siguiente = programacion.Frecuencia == "semanal" ? siguiente.AddDays(7) : siguiente.AddMonths(1);
        return programacion with { Proxima = siguiente };
    }
}
