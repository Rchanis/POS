namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    public Task<string?> Cancelar(CancelacionPedida pedida)
    {
        lock (_candado) return Task.FromResult(CancelarEncargo(pedida));
    }

    private string? CancelarEncargo(CancelacionPedida pedida)
    {
        var cancelacion = pedida.Cancelacion;
        var negocioId = cancelacion.NegocioId;
        if (_encargos.Any(e => e.Key.NegocioId == negocioId && e.Value.Cancelacion?.Id == cancelacion.Id)) return null;
        if (!_encargos.TryGetValue((negocioId, cancelacion.EncargoId), out var encargo)) return "encargo_desconocido";
        if (pedida.Revisar(encargo) is { } rechazo) return rechazo;

        var costos = new Dictionary<Guid, decimal>();
        foreach (var linea in encargo.Lineas)
            if (_delViaje.GetValueOrDefault((negocioId, Cosa.DeEncargo(encargo.Id, linea.Id))) is { Comprada: true, Marca.Precio: { } precio })
                costos[linea.Id] = precio;
        var entra = pedida.LoQueEntra(encargo, costos);
        if (entra is not null)
        {
            foreach (var producto in entra.Nuevos) _productos.Add((negocioId, producto.Id), producto);
            if (!Registrar(entra.Entrada)) throw new InvalidOperationException("Ya hay una Entrada con el id de esta Cancelación.");
        }
        var usuario = _usuarios.Find(u => u.NegocioId == negocioId && u.Id == cancelacion.CanceladoPor)!.Nombre;
        _encargos[(negocioId, encargo.Id)] = encargo with
        {
            Lineas = [.. encargo.Lineas.Select(l => l.Estado.Abierta()
                ? l with
                {
                    Estado = EstadoDeLinea.Cancelado,
                    EntradaNumero = entra?.Numeros.TryGetValue(l.Id, out var numero) == true ? numero : null,
                }
                : l)],
            Devueltos = [.. encargo.Devueltos.Concat(pedida.Devueltos.Select(d => d with { Usuario = usuario })).OrderBy(d => d.DevueltoEn)],
            Cancelacion = cancelacion with { Usuario = usuario },
        };
        MoverSaldo(negocioId, encargo.ClienteId, -pedida.Devueltos.Where(d => d.Metodo == MetodoDePago.SaldoAFavor).Sum(d => d.Monto));
        return null;
    }

    private void MoverSaldo(Guid negocioId, Guid clienteId, decimal monto)
    {
        var cliente = _clientes[(negocioId, clienteId)];
        _clientes[(negocioId, clienteId)] = cliente with { Saldo = cliente.Saldo + monto };
    }

    /// <summary>Como en PostgreSQL: dice si lo cancelado sigue en Existencias.</summary>
    private bool CompletarCostoDeCancelado(Guid negocioId, Guid entradaId, int numero, Guid productoId, decimal costo)
    {
        var encargo = _encargos.Values.FirstOrDefault(e => e.NegocioId == negocioId && e.Cancelacion?.Id == entradaId);
        if (encargo?.Lineas.FirstOrDefault(l => l.EntradaNumero == numero) is not { } linea) return true;
        CambiarLinea(negocioId, encargo.Id, linea.Id, l => l with { Costo = l.Costo ?? costo });
        var cosa = Cosa.DeEncargo(encargo.Id, linea.Id);
        if (_viajesCerrados.FindLast(v => v.NegocioId == negocioId
                && v.Lineas.GetValueOrDefault(cosa)?.Linea is { Comprada: true, Marca.Precio: null }) is { } viaje)
        {
            PonerPrecio(viaje, cosa, costo);
            RecordarPrecio(negocioId, productoId, viaje.Lineas[cosa].Linea.Marca!.ProveedorId, costo, viaje.LlegoEl);
        }
        return linea.Estado != EstadoDeLinea.Entregado;
    }

    /// <summary>Otra Caja ya lo había entregado sin conexión: sale de Existencias, a donde entró al cancelar.</summary>
    private void SacarLoCancelado(Encargo encargo, Venta venta)
    {
        foreach (var linea in encargo.Lineas.Where(l => l is { Estado: EstadoDeLinea.Cancelado, EntradaNumero: not null }
                     && venta.Lineas.Any(v => v.Id == l.Id)))
        {
            var entro = _entradas.Find(e => e.NegocioId == encargo.NegocioId && e.Id == encargo.Cancelacion!.Id)!
                .Lineas[linea.EntradaNumero!.Value - 1];
            var llave = (encargo.NegocioId, entro.ProductoId);
            _existencias[llave] = _existencias[llave].Sacar(linea.Cantidad, sinCosto: entro.Costo is null);
        }
    }
}
