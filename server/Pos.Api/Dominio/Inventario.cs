using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Un movimiento de Existencias de un Producto, para su historial. La Cantidad va en Unidad base, con signo.</summary>
public sealed record MovimientoInventario : IDocumento
{
    public required Guid Id { get; init; }
    public required Guid ProductoId { get; init; }

    /// <summary>"venta" o "entrada".</summary>
    public required string Tipo { get; init; }

    /// <summary>La Venta o la Entrada que lo causó.</summary>
    public required Guid ReferenciaId { get; init; }

    public required decimal Cantidad { get; init; }
    public required decimal ExistenciasDespues { get; init; }

    /// <summary>Costo por Unidad base en ese momento (el de la Entrada, o el promedio al vender).</summary>
    public decimal? Costo { get; init; }

    public Guid UsuarioId { get; init; }
    public string UsuarioNombre { get; init; } = "";
    public string? DeQuien { get; init; }
    public string? Nota { get; init; }

    /// <summary>En un Ajuste: "conteo", "merma", "dano", "robo", "consumo", "devolucionProveedor" u "otro".</summary>
    public string? Motivo { get; init; }

    public required DateTimeOffset FechaHora { get; init; }
}

/// <summary>Mercadería que llegó: varias líneas en cualquier unidad del Producto, con su Costo.</summary>
public sealed record Entrada : IDocumento
{
    public required Guid Id { get; init; }
    public string? DeQuien { get; init; }
    public string? Nota { get; init; }
    public required Guid UsuarioId { get; init; }
    public string UsuarioNombre { get; init; } = "";
    public required DateTimeOffset FechaHora { get; init; }
    public List<LineaEntrada> Lineas { get; init; } = [];

    /// <summary>Una Entrada anulada restó sus Existencias; queda en el historial.</summary>
    public bool Anulada { get; init; }
}

/// <summary>Una línea de Entrada: la Cantidad real en la unidad en que llegó y su Costo por esa unidad.</summary>
public sealed record LineaEntrada(
    Guid ProductoId, string Unidad, decimal Equivalencia, decimal Cantidad, decimal? Costo, decimal CantidadBase, decimal? CostoBase);

/// <summary>Las reglas de Existencias y Costo.</summary>
public static class Existencias
{
    /// <summary>
    /// Cuántas Unidades base hay en una unidad para este Producto: la base, una de sus Presentaciones, su Unidad de
    /// almacén ("almacen") o una estándar convertible. null si no se puede convertir.
    /// </summary>
    public static decimal? Equivalencia(Producto producto, string unidad)
    {
        if (unidad == producto.UnidadBase.Codigo) return 1;
        if (producto.Presentaciones.FirstOrDefault(p => p.Unidad.Codigo == unidad) is { } presentacion) return presentacion.Equivalencia;
        if (unidad == "almacen" && producto.UnidadAlmacen is { } almacen) return almacen.Equivalencia;
        return Medidas.EquivalenciaEstandar(unidad, producto.UnidadBase.Codigo);
    }

    /// <summary>La Equivalencia de lo vendido en una línea: la de su Presentación, o la de su unidad.</summary>
    /// <summary>Existencias bajas: negativas, o en o debajo del Mínimo.</summary>
    public static bool EsBaja(Producto p) => p.LlevaExistencias && (p.Existencias < 0 || (p.Minimo is { } minimo && p.Existencias <= minimo));

    public static decimal EquivalenciaDeLinea(Producto producto, LineaVenta linea) =>
        linea.PresentacionId is { } id && producto.Presentaciones.FirstOrDefault(p => p.Id == id) is { } presentacion
            ? presentacion.Equivalencia
            : Equivalencia(producto, linea.Unidad) ?? 1;

    /// <summary>
    /// (Existencias × Costo + Cantidad × Costo entrada) ÷ (Existencias + Cantidad). Con Existencias en cero o
    /// negativas, o sin Costo anterior, el Costo de la Entrada reemplaza al anterior.
    /// </summary>
    public static decimal CostoPromedio(decimal existencias, decimal? costo, decimal cantidad, decimal costoEntrada) =>
        existencias <= 0 || costo is null
            ? costoEntrada
            : (existencias * costo.Value + cantidad * costoEntrada) / (existencias + cantidad);
}
