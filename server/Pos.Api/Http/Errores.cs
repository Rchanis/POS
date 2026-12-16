namespace Pos.Api.Http;

/// <summary>Forma única de los errores de la API: un código estable para la app y un mensaje legible.</summary>
public sealed record Error(string Codigo, string Mensaje, IReadOnlyList<string>? Campos = null);

public static class Errores
{
    public static IResult Respuesta(int estado, string codigo, string mensaje) =>
        Results.Json(new Error(codigo, mensaje), statusCode: estado);

    public static IResult NoAutenticado() =>
        Respuesta(StatusCodes.Status401Unauthorized, "no_autenticado", "Hace falta iniciar sesión.");

    public static IResult Prohibido() =>
        Respuesta(StatusCodes.Status403Forbidden, "prohibido", "No tienes acceso a este recurso.");

    public static IResult NoEncontrado(string que) =>
        Respuesta(StatusCodes.Status404NotFound, "no_encontrado", $"No se encontró {que}.");

    public static IResult Invalido(string codigo, string mensaje) =>
        Respuesta(StatusCodes.Status400BadRequest, codigo, mensaje);

    public static IResult FaltanCampos(IReadOnlyList<string> campos) =>
        Results.Json(new Error("faltan_campos", "Faltan datos obligatorios: " + string.Join(", ", campos) + ".", campos),
            statusCode: StatusCodes.Status400BadRequest);

    public static IResult SoloDueno() =>
        Respuesta(StatusCodes.Status403Forbidden, "solo_dueno", "Esta acción solo la puede hacer un Dueño.");
}
