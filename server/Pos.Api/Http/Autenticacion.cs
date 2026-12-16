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
            // En Solo consulta se ve y se exporta, pero no se cambia nada (las Cajas suben por su propio grupo).
            if (!HttpMethods.IsGet(http.Request.Method) && !http.Request.Path.Value!.EndsWith("/notificaciones/registro"))
            {
                var negocio = await http.RequestServices.GetRequiredService<IRepositorios>().Negocios.Obtener(negocioId);
                var estado = negocio is null ? Negocios.EstadoDePago.Normal : http.RequestServices.GetRequiredService<Negocios.EstadosDePago>().De(negocio);
                if (estado is Negocios.EstadoDePago.SoloConsulta or Negocios.EstadoDePago.Borrado)
                    return Errores.Respuesta(StatusCodes.Status402PaymentRequired, "solo_consulta",
                        "El pago del POS está vencido: el Negocio está en Solo consulta hasta que se pague.");
            }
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
        var sesion = await repos.Sesiones.Obtener(encabezado["Bearer ".Length..].Trim());
        // Un Usuario desactivado ya no entra, aunque tenga una sesión abierta.
        return sesion is not null && await repos.Usuarios.Obtener(sesion.UsuarioId) is { Activo: true } ? sesion : null;
    }
}

/// <summary>Autenticación de los dispositivos registrados (Caja o Solo administrar).</summary>
public static class AutenticacionDeDispositivo
{
    private const string Clave = "pos.dispositivo";

    public static Dispositivo DispositivoActual(this HttpContext contexto) => (Dispositivo)contexto.Items[Clave]!;

    /// <summary>Grupo /negocios/{negocioId}/caja: exige el token de un dispositivo de ese Negocio.</summary>
    public static RouteGroupBuilder GrupoDeLaCaja(this IEndpointRouteBuilder rutas) =>
        rutas.MapGroup("/negocios/{negocioId:guid}/caja").AddEndpointFilter(async (contexto, siguiente) =>
        {
            var http = contexto.HttpContext;
            var encabezado = http.Request.Headers.Authorization.ToString();
            if (!encabezado.StartsWith("Bearer ", StringComparison.Ordinal) ||
                !Caja.TokensDeDispositivo.Leer(encabezado["Bearer ".Length..].Trim(), out var negocioToken, out var dispositivoId, out var secreto))
                return Errores.NoAutenticado();
            var repos = http.RequestServices.GetRequiredService<IRepositorios>();
            var dispositivo = await repos.Dispositivos.Obtener(negocioToken, dispositivoId);
            if (dispositivo is null || !Caja.TokensDeDispositivo.Verificar(secreto, dispositivo.HashToken))
                return Errores.NoAutenticado();
            if (Guid.Parse((string)http.Request.RouteValues["negocioId"]!) != negocioToken) return Errores.Prohibido();
            http.Items[Clave] = dispositivo;
            return await siguiente(contexto);
        });
}
