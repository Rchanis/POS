using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Algo que el Negocio vende. Existencias y Costo se llevan siempre en su Unidad base.</summary>
public sealed record Producto : IDocumento
{
    public required Guid Id { get; init; }
    public required string Nombre { get; init; }
    public required UnidadMedida UnidadBase { get; init; }

    /// <summary>Precio por Unidad base, con IVA incluido.</summary>
    public decimal? Precio { get; init; }

    /// <summary>Código de barras de la Unidad base.</summary>
    public string? Codigo { get; init; }

    /// <summary>Otras formas de vender el Producto (la pieza de 6 m de un tubo que se vende por metro).</summary>
    public List<Presentacion> Presentaciones { get; init; } = [];

    /// <summary>Unidad opcional para ver y contar Existencias ("3 cajas y 12 lb").</summary>
    public UnidadAlmacen? UnidadAlmacen { get; init; }

    /// <summary>El Cajero escribe el total de la línea al venderlo, partiendo del precio sugerido si hay.</summary>
    public bool PrecioAlVender { get; init; }

    public decimal? PrecioSugerido { get; init; }

    public Guid? CategoriaId { get; init; }

    /// <summary>Color del botón en el Diseño Botones con foto ("#E53935").</summary>
    public string? Color { get; init; }

    /// <summary>Foto del botón, como imagen en base64.</summary>
    public string? Foto { get; init; }

    /// <summary>Existencias en Unidad base; pueden quedar negativas.</summary>
    public decimal Existencias { get; init; }

    /// <summary>Costo promedio por Unidad base. Solo lo ve el Dueño.</summary>
    public decimal? Costo { get; init; }

    /// <summary>Costo por Unidad base de la última Entrada.</summary>
    public decimal? UltimoCosto { get; init; }

    /// <summary>Comida preparada o servicios: no descuentan, no alertan, no se cuentan.</summary>
    public bool LlevaExistencias { get; init; } = true;

    /// <summary>Mínimo opcional: en o bajo él, el Producto sale en "Existencias bajas".</summary>
    public decimal? Minimo { get; init; }

    /// <summary>Creado con Alta rápida desde la Caja; sale en "Por completar" hasta que el Dueño lo edita.</summary>
    public bool AltaRapida { get; init; }

    /// <summary>Una vez que tiene movimientos, la Unidad base queda fija.</summary>
    public bool TieneMovimientos { get; init; }
}

/// <summary>Otra forma de vender un Producto, con su unidad, Equivalencia (en Unidades base), precio y código.</summary>
public sealed record Presentacion
{
    public required Guid Id { get; init; }
    public string? Nombre { get; init; }
    public required UnidadMedida Unidad { get; init; }
    public required decimal Equivalencia { get; init; }
    public required decimal Precio { get; init; }
    public string? Codigo { get; init; }
}

public sealed record UnidadAlmacen(string Nombre, string Plural, decimal Equivalencia);

public sealed record Categoria : IDocumento
{
    public required Guid Id { get; init; }
    public required string Nombre { get; init; }
}
