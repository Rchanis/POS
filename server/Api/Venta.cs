namespace Pos;

/// <summary>Cómo se paga una Venta: con dinero, con el Anticipo que ya se había dejado o quedando a deber.</summary>
public enum FormaDePago { Anticipo, Efectivo, Tarjeta, Transferencia, Fiado }

/// <summary>Monto es lo que paga la Venta. Recibido solo va en efectivo: lo que entregó el Cliente, antes del vuelto.</summary>
public record Pago(FormaDePago Forma, decimal Monto, decimal? Recibido = null, string? Referencia = null, Guid? FotoId = null)
{
    public bool EsDinero => Forma is FormaDePago.Efectivo or FormaDePago.Tarjeta or FormaDePago.Transferencia;
}

/// <summary>Una cosa del Encargo como se vendió; su Precio ya no cambia.</summary>
public record LineaVendida(Guid Id, decimal Precio)
{
    public Guid? ProductoId { get; init; }
    public string Descripcion { get; init; } = "";
    public decimal Cantidad { get; init; }
    /// <summary>
    /// El Costo de lo que se entregó, por unidad; nulo si no se sabe. Nunca le llega al Cajero.
    /// Lo pone Completar desde la línea del Encargo cuando el ticket 10 guarde ahí el Costo de lo apartado.
    /// </summary>
    public decimal? Costo { get; init; }
    /// <summary>Otra Caja ya la había entregado sin conexión: se guarda lo que pasó, pero no se vendió dos veces.</summary>
    public bool Repetida { get; init; }

    public decimal Total => Math.Round(Cantidad * Precio, 2, MidpointRounding.AwayFromZero);
}

/// <summary>
/// Un Cliente se lleva lo apartado de su Encargo. Es por el total entregado y no toca Existencias, porque lo apartado
/// nunca estuvo en ellas. Todavía no lleva Régimen ni impuestos: los agrega el ticket del MVP que los define.
/// </summary>
public record Venta(
    Guid NegocioId, Guid Id, Guid EncargoId, Guid TurnoId, string Numero, Guid VendidaPor, DateTime VendidaEn,
    IReadOnlyList<LineaVendida> Lineas, IReadOnlyList<Pago> Pagos)
{
    /// <summary>
    /// Lo que de verdad salió de lo dejado en el Encargo. Es lo pagado con Anticipo, salvo cuando dos Cajas sin conexión
    /// entregaron la misma línea: lo que se pagó por ella otra vez regresa a lo dejado, y este monto es negativo.
    /// </summary>
    public decimal AnticipoUsado { get; init; }
    /// <summary>Lo que sube el Saldo del Cliente: lo fiado, sin lo de una línea repetida.</summary>
    public decimal Fiado { get; init; }
    /// <summary>El que dice su Ticket, si hubo Fiado.</summary>
    public decimal? SaldoNuevo { get; init; }
    /// <summary>Lo que sobró y se devolvió al entregar.</summary>
    public AnticipoDevuelto? Devuelto { get; init; }
    /// <summary>El nombre de quien la hizo. Solo viene al leerla.</summary>
    public string Usuario { get; init; } = "";

    public decimal Total => Lineas.Sum(l => l.Total);

    public decimal Pagado(FormaDePago forma) => Pagos.Where(p => p.Forma == forma).Sum(p => p.Monto);

    /// <summary>
    /// Lo que se decide con el Encargo y su Cliente bloqueados: completa la Venta o dice por qué no. Con
    /// <paramref name="yaPaso"/> el Cliente ya se llevó las cosas y solo se rechaza lo que no se entiende.
    /// </summary>
    public (string? Rechazo, Venta Venta) Completar(Encargo encargo, Cliente cliente, bool limiteBloquea, bool yaPaso)
    {
        var suyas = encargo.Lineas.ToDictionary(l => l.Id);
        if (!Lineas.All(l => suyas.ContainsKey(l.Id))) return ("linea_desconocida", this);
        if (!yaPaso)
        {
            if (Lineas.Any(l => !suyas[l.Id].Estado.Abierta())) return ("linea_cerrada", this);
            if (Lineas.Any(l => suyas[l.Id].Estado != EstadoDeLinea.Tienda)) return ("no_ha_llegado", this);
            if (Lineas.Any(l => suyas[l.Id].Precio != l.Precio)) return ("entrega_cambio", this);
        }
        // Sin conexión pudo no saber del último cambio, pero cobrar otro precio pide Autorización del Dueño.
        if (Lineas.Any(l => !suyas[l.Id].TuvoElPrecio(l.Precio))) return ("precio_desconocido", this);

        var venta = this with
        {
            Lineas =
            [
                .. Lineas.Select(l => l with
                {
                    ProductoId = suyas[l.Id].ProductoId,
                    Descripcion = suyas[l.Id].Descripcion,
                    Cantidad = suyas[l.Id].Cantidad,
                    Repetida = suyas[l.Id].Estado == EstadoDeLinea.Entregado,
                }),
            ],
        };
        if (venta.Total != Pagos.Sum(p => p.Monto)) return ("pago_no_cuadra", this);

        var vendido = venta.Lineas.Where(l => !l.Repetida).Sum(l => l.Total);
        var dinero = Pagos.Where(p => p.EsDinero).Sum(p => p.Monto);
        var fiado = Math.Clamp(vendido - dinero - Pagado(FormaDePago.Anticipo), 0, Pagado(FormaDePago.Fiado));
        venta = venta with { Fiado = fiado, AnticipoUsado = vendido - dinero - fiado };
        if (yaPaso) return (null, venta);

        if (Pagado(FormaDePago.Anticipo) != encargo.AnticipoPara(venta.Total)) return ("entrega_cambio", this);
        if (Devuelto is { } devuelto)
        {
            var cierra = encargo.Lineas.Where(l => l.Estado.Abierta()).All(l => Lineas.Any(v => v.Id == l.Id));
            if (!cierra || devuelto.Monto != encargo.Dejado - venta.AnticipoUsado) return ("entrega_cambio", this);
        }
        if (fiado > 0)
        {
            if (!cliente.PuedeFiar) return ("no_puede_fiar", this);
            if (limiteBloquea && cliente.Saldo + fiado > cliente.Limite) return ("sobre_el_limite", this);
            venta = venta with { SaldoNuevo = cliente.Saldo + fiado };
        }
        return (null, venta);
    }
}

/// <summary>Lo que sobró de los Anticipos de un Encargo y regresó al Cliente. En efectivo, resta en ese Turno.</summary>
public record AnticipoDevuelto(
    Guid NegocioId, Guid Id, Guid EncargoId, Guid TurnoId, decimal Monto, MetodoDePago Metodo, Guid DevueltoPor,
    DateTime DevueltoEn)
{
    /// <summary>El nombre de quien lo devolvió. Solo viene al leerlo.</summary>
    public string Usuario { get; init; } = "";
}
