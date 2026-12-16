namespace Pos.Api.Dominio;

/// <summary>Una Unidad de medida, predefinida o propia del Negocio.</summary>
public sealed record UnidadMedida(string Codigo, string Nombre, string Plural, int Decimales);

/// <summary>
/// Las Unidades de medida predefinidas. Es la misma lista que el módulo Medidas de la app (ADR 0003: el servidor no
/// comparte código con la app, así que las dos versiones se prueban con los mismos ejemplos del dominio).
/// </summary>
public static class Medidas
{
    public static readonly IReadOnlyList<UnidadMedida> Predefinidas =
    [
        new("pza", "pieza", "piezas", 0),
        new("m", "metro", "metros", 2),
        new("cm", "centímetro", "centímetros", 0),
        new("pie", "pie", "pies", 2),
        new("plg", "pulgada", "pulgadas", 2),
        new("kg", "kilo", "kilos", 3),
        new("lb", "libra", "libras", 3),
        new("oz", "onza", "onzas", 2),
        new("g", "gramo", "gramos", 0),
        new("qq", "quintal", "quintales", 3),
        new("l", "litro", "litros", 3),
        new("gal", "galón", "galones", 3),
    ];

    public static UnidadMedida? Predefinida(string? codigo) => Predefinidas.FirstOrDefault(u => u.Codigo == codigo);
}
