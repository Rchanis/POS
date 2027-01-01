namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly List<Entrada> _entradas = [];
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId), Existencias> _existencias = [];

    public Task<bool> RegistrarEntrada(Entrada entrada)
    {
        lock (_candado)
        {
            var negocioId = entrada.NegocioId;
            if (_entradas.Any(e => e.NegocioId == negocioId && e.Id == entrada.Id)) return Task.FromResult(false);
            // En PostgreSQL lo impiden las llaves foráneas.
            if (!entrada.Lineas.All(l => _productos.ContainsKey((negocioId, l.ProductoId))
                    && (l.ProveedorId is null || _proveedores.ContainsKey((negocioId, l.ProveedorId.Value)))))
                throw new InvalidOperationException("La Entrada nombra algo de otro Negocio.");

            _entradas.Add(entrada);
            foreach (var linea in entrada.Lineas)
            {
                var antes = _existencias.GetValueOrDefault((negocioId, linea.ProductoId), new(linea.ProductoId, 0, null));
                _existencias[(negocioId, linea.ProductoId)] = antes.Recibir(linea.Cantidad, linea.Costo);
                if (linea.ProveedorId is not { } proveedorId) continue;

                var llave = (negocioId, linea.ProductoId, proveedorId);
                _proveedoresDeProductos.TryAdd(llave, null);
                _habituales.TryAdd((negocioId, linea.ProductoId), proveedorId);
                if (_proveedoresDeProductos[llave] is not { } ultimo || ultimo.Fecha <= entrada.Fecha)
                    _proveedoresDeProductos[llave] = (linea.Costo, entrada.Fecha);
            }
            return Task.FromResult(true);
        }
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
