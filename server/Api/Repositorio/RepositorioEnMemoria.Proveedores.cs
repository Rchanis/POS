namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid Id), Proveedor> _proveedores = [];
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId, Guid ProveedorId), (decimal Precio, DateOnly Fecha)?>
        _proveedoresDeProductos = [];
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId), Guid> _habituales = [];

    public Task GuardarProveedor(Proveedor proveedor)
    {
        lock (_candado)
        {
            var llave = (proveedor.NegocioId, proveedor.Id);
            var busqueda = proveedor.Busqueda ?? _proveedores.GetValueOrDefault(llave)?.Busqueda;
            _proveedores[llave] = proveedor with { Busqueda = busqueda == "" ? null : busqueda };
            return Task.CompletedTask;
        }
    }

    public Task<IReadOnlyList<Proveedor>> Proveedores(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Proveedor>>(
                [.. _proveedores.Values.Where(p => p.NegocioId == negocioId).OrderBy(p => p.Nombre, StringComparer.Ordinal)]);
    }

    public Task<IReadOnlyList<ProveedorDeProducto>> ProveedoresDeProductos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<ProveedorDeProducto>>(
                [.. _proveedoresDeProductos.Where(p => p.Key.NegocioId == negocioId).Select(p => new ProveedorDeProducto(
                    p.Key.ProductoId, p.Key.ProveedorId,
                    _habituales[(negocioId, p.Key.ProductoId)] == p.Key.ProveedorId,
                    p.Value?.Precio, p.Value?.Fecha))]);
    }

    public Task AgregarProveedorDeProducto(Guid negocioId, Guid productoId, Guid proveedorId)
    {
        lock (_candado)
        {
            _proveedoresDeProductos.TryAdd((negocioId, productoId, proveedorId), null);
            _habituales.TryAdd((negocioId, productoId), proveedorId);
            return Task.CompletedTask;
        }
    }

    public Task PonerProveedorHabitual(Guid negocioId, Guid productoId, Guid proveedorId)
    {
        lock (_candado)
        {
            _proveedoresDeProductos.TryAdd((negocioId, productoId, proveedorId), null);
            _habituales[(negocioId, productoId)] = proveedorId;
            return Task.CompletedTask;
        }
    }
}
