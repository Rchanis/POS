namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly HashSet<Guid> _limiteBloquea = [];

    public Task<string?> CrearVenta(Venta venta, bool yaPaso)
    {
        lock (_candado)
        {
            var negocioId = venta.NegocioId;
            if (_encargos.Any(e => e.Key.NegocioId == negocioId && e.Value.Ventas.Any(v => v.Id == venta.Id)))
                return Task.FromResult<string?>(null);
            if (!_encargos.TryGetValue((negocioId, venta.EncargoId), out var encargo))
                return Task.FromResult<string?>("encargo_desconocido");
            var cliente = _clientes[(negocioId, encargo.ClienteId)];
            (var rechazo, venta) = venta.Completar(encargo, cliente, _limiteBloquea.Contains(negocioId), yaPaso);
            if (rechazo is null && !_documentos.Add((negocioId, venta.Numero))) rechazo = "numero_repetido";
            if (rechazo is not null) return Task.FromResult<string?>(rechazo);

            SacarLoCancelado(encargo, venta);
            var usuario = _usuarios.Find(u => u.NegocioId == negocioId && u.Id == venta.VendidaPor)!.Nombre;
            _encargos[(negocioId, encargo.Id)] = encargo with
            {
                Lineas = [.. encargo.Lineas.Select(l =>
                    venta.Lineas.Any(v => v.Id == l.Id) ? l with { Estado = EstadoDeLinea.Entregado } : l)],
                Ventas = [.. encargo.Ventas.Append(venta with { Usuario = usuario, Devuelto = null }).OrderBy(v => v.VendidaEn)],
                Devueltos = venta.Devuelto is { } devuelto
                    ? [.. encargo.Devueltos.Append(devuelto with { Usuario = usuario }).OrderBy(d => d.DevueltoEn)]
                    : encargo.Devueltos,
            };
            MoverSaldo(negocioId, cliente.Id, venta.Fiado);
            return Task.FromResult<string?>(null);
        }
    }

    public Task<string?> DevolverAnticipo(AnticipoDevuelto devuelto, bool soloSiSobra)
    {
        lock (_candado)
        {
            var llave = (devuelto.NegocioId, devuelto.EncargoId);
            if (_encargos.Any(e => e.Key.NegocioId == devuelto.NegocioId && e.Value.Devueltos.Any(d => d.Id == devuelto.Id)))
                return Task.FromResult<string?>(null);
            if (!_encargos.TryGetValue(llave, out var encargo)) return Task.FromResult<string?>("encargo_desconocido");
            if (soloSiSobra && devuelto.Monto > encargo.Sobra) return Task.FromResult<string?>("devolucion_de_mas");
            var usuario = _usuarios.Find(u => u.NegocioId == devuelto.NegocioId && u.Id == devuelto.DevueltoPor)!.Nombre;
            _encargos[llave] = encargo with
            {
                Devueltos = [.. encargo.Devueltos.Append(devuelto with { Usuario = usuario }).OrderBy(d => d.DevueltoEn)],
            };
            return Task.FromResult<string?>(null);
        }
    }

    public Task<bool> CambiarFiado(Guid negocioId, Guid clienteId, bool puedeFiar, decimal? limite)
    {
        lock (_candado)
        {
            if (!_clientes.TryGetValue((negocioId, clienteId), out var cliente)) return Task.FromResult(false);
            _clientes[(negocioId, clienteId)] = cliente with { PuedeFiar = puedeFiar, Limite = limite };
            return Task.FromResult(true);
        }
    }

    public Task<bool> LimiteBloquea(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(_limiteBloquea.Contains(negocioId));
    }

    public Task GuardarLimiteBloquea(Guid negocioId, bool bloquea)
    {
        lock (_candado)
        {
            if (bloquea) _limiteBloquea.Add(negocioId);
            else _limiteBloquea.Remove(negocioId);
            return Task.CompletedTask;
        }
    }
}
