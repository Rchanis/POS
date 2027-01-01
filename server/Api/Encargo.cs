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

    /// <summary>Sus entregas, de la más vieja a la más nueva.</summary>
    public IReadOnlyList<Venta> Ventas { get; init; } = [];

    /// <summary>De lo más viejo a lo más nuevo.</summary>
    public IReadOnlyList<AnticipoDevuelto> Devueltos { get; init; } = [];

    /// <summary>Nula si no se ha cancelado.</summary>
    public Cancelacion? Cancelacion { get; init; }

    /// <summary>Lo que vale lo que falta entregar.</summary>
    public decimal PorEntregar => Lineas.Where(l => l.Estado.Abierta()).Sum(l => l.Total);

    /// <summary>
    /// Lo que falta pagar. El único lugar que lo calcula en el servidor; en la app es Encargo.falta, y
    /// ejemplos/anticipos.json prueba los dos.
    /// </summary>
    public decimal Falta => Math.Max(0, PorEntregar - Dejado);

    /// <summary>
    /// Lo que el Cliente dejó de más: bajó el precio, o dos Cajas sin conexión recibieron Anticipos o cobraron lo mismo.
    /// </summary>
    public decimal Sobra => Math.Max(0, Dejado - PorEntregar);

    /// <summary>
    /// El dinero del Cliente que queda en el Encargo: sus Anticipos, menos lo usado en entregas, lo devuelto y lo que se
    /// quedó la tienda. Negativo: dos Cajas sin conexión usaron o devolvieron lo mismo, y eso falta cobrarlo.
    /// </summary>
    public decimal Dejado => SinUsar - Quedado;

    /// <summary>
    /// Lo que se quedó la tienda al cancelar: no es Venta ni mueve la Caja. Baja si una entrega sin conexión que llega
    /// después usó ese dinero.
    /// </summary>
    public decimal Quedado =>
        Cancelacion is { Destino: DestinoDelAnticipo.Quedarse, Monto: var monto } ? Math.Clamp(SinUsar, 0, monto) : 0;

    private decimal SinUsar =>
        Anticipos.Sum(a => a.Monto) - Ventas.Sum(v => v.AnticipoUsado) - Devueltos.Sum(d => d.Monto);

    /// <summary>Lo que se usa de lo dejado al entregar algo que vale <paramref name="total"/>: todo lo que quepa.</summary>
    public decimal AnticipoPara(decimal total) => Math.Clamp(Dejado, 0, total);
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

    /// <summary>
    /// Estaba en la tienda al cancelar y entró a Existencias en esa línea de la Entrada de la Cancelación. Sigue aquí si
    /// después se supo que otra Caja ya la había entregado.
    /// </summary>
    public int? EntradaNumero { get; init; }

    public decimal Total => Math.Round(Cantidad * Precio, 2, MidpointRounding.AwayFromZero);

    /// <summary>Del más viejo al más nuevo.</summary>
    public IReadOnlyList<CambioDePrecio> Cambios { get; init; } = [];

    /// <summary>A lo más uno por Proveedor. Siempre vacío si es un Producto: los códigos son del Producto.</summary>
    public IReadOnlyList<CodigoEnProveedor> Codigos { get; init; } = [];

    /// <summary>El de ahora o uno de antes.</summary>
    public bool TuvoElPrecio(decimal precio) =>
        precio == Precio || Cambios.Any(c => c.Antes == precio || c.Despues == precio);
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
