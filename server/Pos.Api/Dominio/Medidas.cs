using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Una Unidad de medida, predefinida o propia del Negocio.</summary>
public sealed record UnidadMedida(string Codigo, string Nombre, string Plural, int Decimales);

/// <summary>Unidad de medida propia del Negocio (porción, bandeja, caja…), sin conversión estándar.</summary>
public sealed record UnidadPropia : IDocumento
{
    public required Guid Id { get; init; }
    public required string Codigo { get; init; }
    public required string Nombre { get; init; }
    public required string Plural { get; init; }
    public required int Decimales { get; init; }

    public UnidadMedida ComoUnidad() => new(Codigo, Nombre, Plural, Decimales);
}

/// <summary>
/// Las Unidades de medida predefinidas y sus conversiones estándar. Es la misma tabla que el módulo Medidas de la app
/// (ADR 0003: no comparten código, así que las dos versiones se prueban con los mismos ejemplos del dominio).
/// </summary>
public static class Medidas
{
    private const decimal LibraEnKilos = 0.45359237m;
    private const decimal GalonEnLitros = 3.785411784m;

    private sealed record Fila(UnidadMedida Unidad, string Dimension, decimal Factor);

    private static readonly Fila[] Tabla =
    [
        new(new("pza", "pieza", "piezas", 0), "conteo", 1m),
        new(new("m", "metro", "metros", 2), "longitud", 1m),
        new(new("cm", "centímetro", "centímetros", 0), "longitud", 0.01m),
        new(new("pie", "pie", "pies", 2), "longitud", 0.3048m),
        new(new("plg", "pulgada", "pulgadas", 2), "longitud", 0.0254m),
        new(new("kg", "kilo", "kilos", 3), "peso", 1m),
        new(new("lb", "libra", "libras", 3), "peso", LibraEnKilos),
        new(new("oz", "onza", "onzas", 2), "peso", LibraEnKilos / 16),
        new(new("g", "gramo", "gramos", 0), "peso", 0.001m),
        new(new("qq", "quintal", "quintales", 3), "peso", 100 * LibraEnKilos),
        new(new("l", "litro", "litros", 3), "volumen", 1m),
        new(new("gal", "galón", "galones", 3), "volumen", GalonEnLitros),
    ];

    public static readonly IReadOnlyList<UnidadMedida> Predefinidas = Tabla.Select(p => p.Unidad).ToList();

    public static UnidadMedida? Predefinida(string? codigo) => Tabla.FirstOrDefault(p => p.Unidad.Codigo == codigo)?.Unidad;

    /// <summary>Cuántas <paramref name="a"/> hay en una <paramref name="de"/> por conversión estándar, o null.</summary>
    public static decimal? EquivalenciaEstandar(string de, string a)
    {
        var origen = Tabla.FirstOrDefault(p => p.Unidad.Codigo == de);
        var destino = Tabla.FirstOrDefault(p => p.Unidad.Codigo == a);
        if (origen is null || destino is null || origen.Dimension != destino.Dimension) return null;
        return origen.Factor / destino.Factor;
    }

    /// <summary>Pasa una Cantidad de una forma de venta a la Unidad base, redondeada a sus decimales.</summary>
    public static decimal ABase(decimal cantidad, decimal equivalencia, UnidadMedida unidadBase) =>
        Math.Round(cantidad * equivalencia, unidadBase.Decimales, MidpointRounding.AwayFromZero);
}
