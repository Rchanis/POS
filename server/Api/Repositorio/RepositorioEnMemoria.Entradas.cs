namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly List<Entrada> _entradas = [];
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId), Existencias> _existencias = [];

    public Task<bool> RegistrarEntrada(Entrada entrada)
    {
        lock (_candado)
        {
            if (!Registrar(entrada)) return Task.FromResult(false);
            // La de un Viaje no pasa por aquí: ahí cada cosa dejó de usarlo cuando se compró (ver LeerConfirmados).
            DejarDeUsar(entrada);
            return Task.FromResult(true);
        }
    }

    private bool Registrar(Entrada entrada)
    {
        var negocioId = entrada.NegocioId;
        if (_entradas.Any(e => e.NegocioId == negocioId && e.Id == entrada.Id)) return false;
        // En PostgreSQL lo impiden las llaves foráneas.
        if (!entrada.Lineas.All(l => _productos.ContainsKey((negocioId, l.ProductoId))
                && (l.ProveedorId is null || _proveedores.ContainsKey((negocioId, l.ProveedorId.Value)))))
            throw new InvalidOperationException("La Entrada nombra algo de otro Negocio.");

        _entradas.Add(entrada);
        foreach (var linea in entrada.Lineas)
        {
            var antes = _existencias.GetValueOrDefault((negocioId, linea.ProductoId), new(linea.ProductoId, 0, null));
            _existencias[(negocioId, linea.ProductoId)] = antes.Recibir(linea.Cantidad, linea.Costo);
            RecordarPrecio(negocioId, linea.ProductoId, linea.ProveedorId, linea.Costo, entrada.Fecha);
        }
        return true;
    }

    private void RecordarPrecio(Guid negocioId, Guid productoId, Guid? proveedorId, decimal? costo, DateOnly fecha)
    {
        if (proveedorId is null) return;
        var llave = (negocioId, productoId, proveedorId.Value);
        _proveedoresDeProductos.TryAdd(llave, null);
        _habituales.TryAdd((negocioId, productoId), proveedorId.Value);
        if (costo is not null && !(_proveedoresDeProductos[llave]?.Fecha > fecha))
            _proveedoresDeProductos[llave] = (costo.Value, fecha);
    }

    public Task<Entrada?> Entrada(Guid negocioId, Guid entradaId)
    {
        lock (_candado) return Task.FromResult(_entradas.Find(e => e.NegocioId == negocioId && e.Id == entradaId));
    }

    public Task<IReadOnlyList<Entrada>> Entradas(Guid negocioId, int cuantas)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Entrada>>(
                [.. _entradas.AsEnumerable().Reverse().Where(e => e.NegocioId == negocioId)
                    .OrderByDescending(e => e.Fecha).Take(cuantas)]);
    }

    public Task<IReadOnlyList<Existencias>> Existencias(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Existencias>>(
                [.. _existencias.Where(e => e.Key.NegocioId == negocioId).Select(e => e.Value)]);
    }
}
