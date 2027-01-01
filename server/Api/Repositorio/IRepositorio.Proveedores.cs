namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>Crea o corrige. Sin Busqueda deja la que tenía; vacía la quita.</summary>
    Task GuardarProveedor(Proveedor proveedor);
    /// <summary>Por nombre.</summary>
    Task<IReadOnlyList<Proveedor>> Proveedores(Guid negocioId);

    /// <summary>Los de todos los Productos del Negocio.</summary>
    Task<IReadOnlyList<ProveedorDeProducto>> ProveedoresDeProductos(Guid negocioId);
    /// <summary>Si ya lo tiene, no cambia nada. El primero de un Producto queda como habitual.</summary>
    Task AgregarProveedorDeProducto(Guid negocioId, Guid productoId, Guid proveedorId);
    /// <summary>Si el Producto todavía no lo tiene, también lo agrega.</summary>
    Task PonerProveedorHabitual(Guid negocioId, Guid productoId, Guid proveedorId);
}
