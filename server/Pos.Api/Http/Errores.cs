namespace Pos.Api.Http;

/// <summary>Forma única de los errores de la API: un código estable para la app y un mensaje legible.</summary>
public sealed record Error(string Codigo, string Mensaje);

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
}
