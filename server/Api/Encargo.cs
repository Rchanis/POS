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

    /// <summary>Del más viejo al más nuevo.</summary>
    public IReadOnlyList<Anticipo> Anticipos { get; init; } = [];

    /// <summary>Lo que vale lo que falta entregar.</summary>
    public decimal PorEntregar => Lineas.Where(l => l.Estado.Abierta()).Sum(l => l.Total);

    /// <summary>
    /// Lo que falta pagar. El único lugar que lo calcula en el servidor; en la app es Encargo.falta, y
    /// ejemplos/anticipos.json prueba los dos.
    /// </summary>
    public decimal Falta => Math.Max(0, PorEntregar - Dejado);

    /// <summary>Lo que el Cliente dejó de más: bajó el precio, o dos Cajas recibieron Anticipos sin conexión.</summary>
    public decimal Sobra => Math.Max(0, Dejado - PorEntregar);

    public decimal Dejado => Anticipos.Sum(a => a.Monto);
}

/// <summary>
/// Una cosa del Encargo. Sin ProductoId es algo descrito con palabras; con él, Descripcion es el nombre que tenía.
/// El CostoEstimado, el Costo y los Codigos no los ve el Cajero.
/// </summary>
public record LineaDeEncargo(
    Guid Id, Guid? ProductoId, string Descripcion, decimal Cantidad, decimal Precio, decimal? CostoEstimado,
    string? Enlace, Guid? FotoId, EstadoDeLinea Estado)
{
    /// <summary>Lo que costó cada una, cuando llegó en un Viaje; nulo si no se sabe. No se promedia con el del Producto.</summary>
    public decimal? Costo { get; init; }

    public decimal Total => Math.Round(Cantidad * Precio, 2, MidpointRounding.AwayFromZero);

    /// <summary>Del más viejo al más nuevo.</summary>
    public IReadOnlyList<CambioDePrecio> Cambios { get; init; } = [];

    /// <summary>A lo más uno por Proveedor. Siempre vacío si es un Producto: los códigos son del Producto.</summary>
    public IReadOnlyList<CodigoEnProveedor> Codigos { get; init; } = [];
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
