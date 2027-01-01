namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>Si ya existe, no cambia nada.</summary>
    Task CrearProducto(Producto producto);
    /// <summary>Por nombre.</summary>
    Task<IReadOnlyList<Producto>> Productos(Guid negocioId);
}
