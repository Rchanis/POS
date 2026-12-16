using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>
/// Una Venta tal como la cobró la Caja. El servidor la guarda tal cual: nunca recalcula precios.
/// </summary>
public sealed record Venta : IDocumento
{
    public required Guid Id { get; init; }
    public Guid CajaId { get; init; }
    public required string Serie { get; init; }
    public required string Numero { get; init; }
    public required DateTimeOffset FechaHora { get; init; }
    public string Moneda { get; init; } = "GTQ";
    public Regimen Regimen { get; init; }
    public required Guid TurnoId { get; init; }
    public required Guid UsuarioId { get; init; }
    public string UsuarioNombre { get; init; } = "";
    public Receptor Receptor { get; init; } = new("CF", null, null);

    /// <summary>El Cliente registrado, si se eligió uno (para Fiado y para buscar sus Ventas).</summary>
    public Guid? ClienteId { get; init; }
    public List<LineaVenta> Lineas { get; init; } = [];
    /// <summary>El Monto de cada Pago es lo aplicado a la Venta: el efectivo ya viene neto del vuelto (lo recibido va aparte).</summary>
    public List<PagoVenta> Pagos { get; init; } = [];

    /// <summary>Solo informativo: ya está descontado del Monto del efectivo.</summary>
    public decimal Vuelto { get; init; }
    public required decimal Total { get; init; }
    public decimal? Gravable { get; init; }
    public decimal? Iva { get; init; }

    /// <summary>"vigente" o "anulada".</summary>
    public string Estado { get; init; } = "vigente";

    /// <summary>Quién pidió la Anulación, quién la autorizó y por qué. La Venta no se borra.</summary>
    public Anulacion? Anulacion { get; init; }

    /// <summary>Devoluciones hechas sobre esta Venta, para no devolver más de lo vendido.</summary>
    public List<Devolucion> Devoluciones { get; init; } = [];

    /// <summary>"autorizada sobre el límite", "comprobante pendiente", "subida desde un dispositivo dado de baja"…</summary>
    public List<string> Marcas { get; init; } = [];

    /// <summary>Campos FEL reservados: en el MVP la Factura se emite fuera del POS.</summary>
    public Fel Fel { get; init; } = new();

    /// <summary>Lo que el Dueño debe hacer en su facturador porque anuló o devolvió esta Venta ya facturada.</summary>
    public List<PendienteFel> PendientesFel { get; init; } = [];

    public DateTimeOffset RecibidaEn { get; init; }
}

/// <summary>Una Devolución total o parcial: por línea y Cantidad, con el dinero que sale del Turno abierto.</summary>
public sealed record Devolucion
{
    public required Guid Id { get; init; }
    public required Guid VentaId { get; init; }
    public required string VentaNumero { get; init; }
    public required Guid TurnoId { get; init; }
    public required List<LineaDevuelta> Lineas { get; init; }

    /// <summary>Lo devuelto, al precio cobrado proporcional.</summary>
    public required decimal Monto { get; init; }

    /// <summary>Lo que sale en dinero por <see cref="Metodo"/> (el Monto menos lo que bajó el Saldo del Cliente).</summary>
    public decimal Dinero { get; init; }

    public required string Metodo { get; init; }

    /// <summary>Lo que bajó el Saldo del Cliente: primero lo fiado, y lo que sobre si quedó como Saldo a favor.</summary>
    public decimal ACuenta { get; init; }

    public Guid? ClienteId { get; init; }
    public decimal? SaldoNuevo { get; init; }
    public Guid PedidoPor { get; init; }
    public string PedidoPorNombre { get; init; } = "";
    public Guid AutorizadoPor { get; init; }
    public required DateTimeOffset Fecha { get; init; }

    /// <summary>Si la Venta estaba facturada: "notaCredito" o "corregirFacturaDiaria".</summary>
    public string? PendienteFel { get; init; }
}

/// <summary>Destino: "existencias", o a pérdida como "merma", "vencido" o "dano".</summary>
public sealed record LineaDevuelta(int Indice, string Descripcion, decimal Cantidad, string Unidad, decimal Monto, string Destino);

public sealed record Anulacion(
    string Motivo, Guid PedidoPor, string PedidoPorNombre, Guid AutorizadoPor, string AutorizadoPorNombre, DateTimeOffset Fecha);

/// <summary>A quién se le vende: Consumidor Final (CF), NIT o CUI.</summary>
public sealed record Receptor(string Tipo, string? Documento, string? Nombre);

public sealed record LineaVenta
{
    public Guid? ProductoId { get; init; }
    public Guid? PresentacionId { get; init; }
    public required string Descripcion { get; init; }
    public required decimal Cantidad { get; init; }
    public required string Unidad { get; init; }
    public string? Nota { get; init; }
    public decimal PrecioLista { get; init; }
    public decimal PrecioCobrado { get; init; }
    public decimal Descuento { get; init; }
    public required decimal Total { get; init; }
    public decimal? Gravable { get; init; }
    public decimal? Iva { get; init; }
    public decimal? Costo { get; init; }
    public Guid? AutorizadoPor { get; init; }
}

public sealed record PagoVenta
{
    public required string Metodo { get; init; }
    public required decimal Monto { get; init; }
    public decimal? Recibido { get; init; }
    public Comprobante? Comprobante { get; init; }
}

/// <summary>Comprobante de pago: foto o número de referencia.</summary>
public sealed record Comprobante(string? Referencia, string? Foto);

public sealed record Fel
{
    public string? Estado { get; init; }
    public string? Tipo { get; init; }
    public string? Uuid { get; init; }
    public string? Serie { get; init; }
    public string? Numero { get; init; }
    public string? Certificador { get; init; }
    public string? NumeroAcceso { get; init; }
    public string? Xml { get; init; }

    /// <summary>Cuándo la marcó el Dueño como facturada fuera del POS.</summary>
    public DateTimeOffset? FacturadaEn { get; init; }
}

/// <summary>
/// Un pendiente en "Para facturar": "anularFel", "notaCredito" o "corregirFacturaDiaria". El Dueño lo hace en su facturador
/// y lo marca hecho.
/// </summary>
public sealed record PendienteFel(Guid Id, string Tipo, DateTimeOffset Fecha, Guid? DevolucionId = null)
{
    public DateTimeOffset? HechoEn { get; init; }
}
