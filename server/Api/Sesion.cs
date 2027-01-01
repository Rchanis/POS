using Pos.Repositorio;

namespace Pos;

/// <summary>El Usuario que llama, ya comprobado contra el Negocio de la ruta.</summary>
public class Sesion
{
    public Usuario Usuario { get; set; } = null!;
    public Guid NegocioId => Usuario.NegocioId;
}

public static class Rutas
{
    /// <summary>
    /// Grupo /negocios/{negocioId}: comprueba al Usuario y convierte cada Rechazo en respuesta.
    /// SOLO DESARROLLO: cree el encabezado X-Usuario sin pedir contraseña; por eso Program.cs no arranca en otro ambiente.
    /// </summary>
    public static RouteGroupBuilder MapNegocio(this IEndpointRouteBuilder rutas)
    {
        var grupo = rutas.MapGroup("/negocios/{negocioId:guid}");
        grupo.AddEndpointFilter(async (contexto, siguiente) =>
        {
            var http = contexto.HttpContext;
            var negocioId = Guid.Parse((string)http.GetRouteValue("negocioId")!);
            var usuario = Guid.TryParse(http.Request.Headers["X-Usuario"], out var usuarioId)
                ? await http.RequestServices.GetRequiredService<IRepositorio>().Usuario(negocioId, usuarioId)
                : null;
            if (usuario is null) return Respuesta("sin_usuario", StatusCodes.Status401Unauthorized);
            http.RequestServices.GetRequiredService<Sesion>().Usuario = usuario;
            try
            {
                return await siguiente(contexto);
            }
            catch (Rechazo rechazo)
            {
                return Respuesta(rechazo.Codigo, rechazo.Estado);
            }
        });
        return grupo;
    }

    public static RouteHandlerBuilder SoloDueno(this RouteHandlerBuilder ruta) =>
        ruta.AddEndpointFilter(async (contexto, siguiente) =>
            contexto.HttpContext.RequestServices.GetRequiredService<Sesion>().Usuario.Rol == Rol.Dueno
                ? await siguiente(contexto)
                : throw new Rechazo("solo_dueno", StatusCodes.Status403Forbidden));

    /// <summary>Para lo nuevo que pide conexión. Lo que sube por la cola no pasa por aquí.</summary>
    public static RouteHandlerBuilder Requiere(this RouteHandlerBuilder ruta, Funcion funcion) =>
        ruta.AddEndpointFilter(async (contexto, siguiente) =>
        {
            var servicios = contexto.HttpContext.RequestServices;
            var encendidas = await servicios.GetRequiredService<Funciones>()
                .Encendidas(servicios.GetRequiredService<Sesion>().NegocioId);
            return encendidas.Contains(funcion) ? await siguiente(contexto) : throw new Rechazo("funcion_apagada");
        });

    private static IResult Respuesta(string codigo, int estado) => Results.Json(new { codigo }, statusCode: estado);
}
