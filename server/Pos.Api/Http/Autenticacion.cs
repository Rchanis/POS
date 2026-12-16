using Pos.Api.Dominio;
using Pos.Api.Repositorios;

namespace Pos.Api.Http;

/// <summary>
/// Lee el token Bearer y deja la sesión en el contexto. Todo grupo /negocios/{negocioId} exige que la sesión sea de ese Negocio.
/// </summary>
public static class Autenticacion
{
    private const string Clave = "pos.sesion";

    public static Sesion SesionActual(this HttpContext contexto) => (Sesion)contexto.Items[Clave]!;

    /// <summary>Grupo de rutas de un Negocio: exige sesión y que el Negocio sea el de la sesión.</summary>
    public static RouteGroupBuilder GrupoDelNegocio(this IEndpointRouteBuilder rutas) =>
        rutas.MapGroup("/negocios/{negocioId:guid}").AddEndpointFilter(async (contexto, siguiente) =>
        {
            var http = contexto.HttpContext;
            var sesion = await LeerSesion(http);
            if (sesion is null) return Errores.NoAutenticado();
            var negocioId = Guid.Parse((string)http.Request.RouteValues["negocioId"]!);
            if (negocioId != sesion.NegocioId) return Errores.Prohibido();
            http.Items[Clave] = sesion;
            return await siguiente(contexto);
        });

    /// <summary>La ruta solo la puede usar una sesión de Dueño.</summary>
    public static TBuilder SoloDueno<TBuilder>(this TBuilder ruta) where TBuilder : IEndpointConventionBuilder =>
        ruta.AddEndpointFilter(async (contexto, siguiente) =>
            contexto.HttpContext.SesionActual().Rol == Rol.Dueno ? await siguiente(contexto) : Errores.SoloDueno());

    private static async Task<Sesion?> LeerSesion(HttpContext http)
    {
        var encabezado = http.Request.Headers.Authorization.ToString();
        if (!encabezado.StartsWith("Bearer ", StringComparison.Ordinal)) return null;
        var repos = http.RequestServices.GetRequiredService<IRepositorios>();
        return await repos.Sesiones.Obtener(encabezado["Bearer ".Length..].Trim());
    }
}
