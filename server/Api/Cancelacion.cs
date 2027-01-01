namespace Pos;

public enum MotivoDeCancelar { NoSeConsiguio, YaNoLoQuiere }

/// <summary>Qué pasa con el Anticipo de un Encargo que se cancela.</summary>
public enum DestinoDelAnticipo
{
    Devolver,
    /// <summary>Saldo a favor del Cliente.</summary>
    AFavor,
    /// <summary>Se lo queda la tienda. No es una Venta ni mueve la Caja.</summary>
    Quedarse,
}

/// <summary>
/// Un Encargo deja de estar abierto sin entregarse. Solo cancela sus líneas abiertas: lo ya entregado y su Venta no cambian.
/// Monto es lo que había dejado el Cliente en ese momento; con cero, no hay Destino.
/// </summary>
public record Cancelacion(
    Guid NegocioId, Guid Id, Guid EncargoId, MotivoDeCancelar Motivo, DestinoDelAnticipo? Destino, decimal Monto,
    Guid CanceladoPor, DateTime CanceladoEn)
{
    /// <summary>El nombre de quien lo canceló. Solo viene al leerla.</summary>
    public string Usuario { get; init; } = "";
}

/// <summary>
/// Lo que la persona vio y decidió. Lineas son las que vio abiertas; Devueltos, a dónde va el Monto: dinero de un Turno o
/// Saldo a favor. Fecha es el día de la Entrada de lo que ya estaba en la tienda.
/// </summary>
public record CancelacionPedida(
    Cancelacion Cancelacion, DateOnly Fecha, IReadOnlyList<Guid> Lineas, IReadOnlyList<AnticipoDevuelto> Devueltos, bool EsDueno)
{
    /// <summary>Se decide con el Encargo bloqueado. Nulo: se puede cancelar.</summary>
    public string? Revisar(Encargo encargo)
    {
        var abiertas = encargo.Lineas.Where(l => l.Estado.Abierta()).Select(l => l.Id).ToHashSet();
        if (abiertas.Count == 0) return "encargo_cerrado";
        // Cuando exista la Autorización del Dueño (MVP 19 y 21), aquí también valdrá la que se pida en la sesión del Cajero.
        if (encargo.Dejado != 0 && !EsDueno) return "cancelar_pide_dueno";
        if (!abiertas.SetEquals(Lineas) || Cancelacion.Monto != Math.Max(0, encargo.Dejado)) return "encargo_cambio";
        return Cancelacion.Destino == DestinoDelAnticipo.Devolver && !CabeEnLoPagado(encargo) ? "devolucion_de_mas" : null;
    }

    /// <summary>Por cada método no regresa más de lo que entró por él. En efectivo sí: el Dueño lo puede cambiar a efectivo.</summary>
    private bool CabeEnLoPagado(Encargo encargo) => Devueltos.Where(d => d.Metodo != MetodoDePago.Efectivo).All(d =>
        d.Monto <= encargo.Anticipos.Where(a => a.Metodo == d.Metodo).Sum(a => a.Monto)
            - encargo.Devueltos.Where(a => a.Metodo == d.Metodo).Sum(a => a.Monto));

    /// <summary>
    /// Lo que entra a Existencias porque ya estaba en la tienda; nulo si nada. Lo comprado que no ha llegado entra con su
    /// Viaje. <paramref name="costos"/> son los del Viaje abierto, para lo que llegó antes de cerrarlo.
    /// </summary>
    public EntradaDeCancelacion? LoQueEntra(Encargo encargo, IReadOnlyDictionary<Guid, decimal> costos)
    {
        var (nuevos, lineas, numeros) = (new List<Producto>(), new List<LineaDeEntrada>(), new Dictionary<Guid, int>());
        foreach (var l in encargo.Lineas.Where(l => l.Estado == EstadoDeLinea.Tienda))
        {
            if (l.ProductoId is null)
                nuevos.Add(new(encargo.NegocioId, Guid.NewGuid(), l.Descripcion, l.Precio, PorCompletar: true));
            var costo = l.Costo ?? (costos.TryGetValue(l.Id, out var delViaje) ? delViaje : null);
            // Sin Proveedor: su último precio lo guarda el Viaje, con la fecha de la compra.
            lineas.Add(new(l.ProductoId ?? nuevos[^1].Id, l.Cantidad, costo, null));
            numeros[l.Id] = lineas.Count;
        }
        return lineas.Count == 0 ? null : new(
            new(encargo.NegocioId, Cancelacion.Id, Fecha, "", "", Cancelacion.CanceladoPor, lineas), nuevos, numeros);
    }
}

/// <summary>Numeros dice, por línea del Encargo, cuál de la Entrada es.</summary>
public record EntradaDeCancelacion(Entrada Entrada, IReadOnlyList<Producto> Nuevos, IReadOnlyDictionary<Guid, int> Numeros);
