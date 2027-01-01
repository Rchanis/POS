namespace Pos;

/// <summary>Cada línea tiene el suyo; el del Encargo no se guarda, se deduce de ellas.</summary>
public enum EstadoDeLinea { Pendiente, Comprado, Tienda, Entregado, Cancelado }

public static class EstadosDeLinea
{
    /// <summary>Un Encargo está abierto mientras le quede una línea abierta.</summary>
    public static bool Abierta(this EstadoDeLinea estado) =>
        estado is not (EstadoDeLinea.Entregado or EstadoDeLinea.Cancelado);

    public static bool YaLlego(this EstadoDeLinea estado) => estado is EstadoDeLinea.Tienda or EstadoDeLinea.Entregado;
}

/// <summary>Lo que un Cliente pide y el Negocio todavía no le entrega. No es una Venta ni toca Existencias.</summary>
public record Encargo(
    Guid NegocioId, Guid Id, Guid ClienteId, string? Nota, Guid AnotadoPor, DateTime AnotadoEn,
    IReadOnlyList<LineaDeEncargo> Lineas)
{
    public const decimal PorcentajeSugeridoInicial = 20m;
}

/// <summary>
/// Una cosa del Encargo. Sin ProductoId es algo descrito con palabras; con él, Descripcion es el nombre que tenía.
/// El CostoEstimado no lo ve el Cajero.
/// </summary>
public record LineaDeEncargo(
    Guid Id, Guid? ProductoId, string Descripcion, decimal Cantidad, decimal Precio, decimal? CostoEstimado,
    string? Enlace, Guid? FotoId, EstadoDeLinea Estado)
{
    /// <summary>Del más viejo al más nuevo.</summary>
    public IReadOnlyList<CambioDePrecio> Cambios { get; init; } = [];
}

public record CambioDePrecio(string Usuario, DateTime En, decimal Antes, decimal Despues);

public enum ResultadoDePrecio
{
    Hecho,
    /// <summary>No hay una línea abierta así.</summary>
    LineaCerrada,
    /// <summary>Otro lo cambió después de que esta persona lo vio. No se guardó.</summary>
    YaCambio,
}

public record Foto(Guid NegocioId, Guid Id, string Tipo, byte[] Datos);
