namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid Id), Producto> _productos = [];

    public Task CrearProducto(Producto producto)
    {
        lock (_candado)
        {
            _productos.TryAdd((producto.NegocioId, producto.Id), producto);
            return Task.CompletedTask;
        }
    }

    public Task<IReadOnlyList<Producto>> Productos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Producto>>(
                [.. _productos.Values.Where(p => p.NegocioId == negocioId).OrderBy(p => p.Nombre, StringComparer.Ordinal)]);
    }
}
