namespace Pos.Repositorio;

/// <summary>Los Códigos del proveedor. Salen de aquí aunque la Función esté apagada: quien responde decide si van.</summary>
public partial interface IRepositorio
{
    /// <summary>Por Producto; los que no tienen no salen.</summary>
    Task<IReadOnlyDictionary<Guid, IReadOnlyList<CodigoEnProveedor>>> CodigosDeProductos(Guid negocioId);
    /// <summary>Con nulo lo quita. Si el Producto todavía no tenía a ese Proveedor, al poner el código también se lo agrega.</summary>
    Task PonerCodigoDeProducto(Guid negocioId, Guid productoId, Guid proveedorId, string? codigo);
    /// <summary>Con nulo lo quita. Falso: no hay una línea así, o es de un Producto y el código es del Producto.</summary>
    Task<bool> PonerCodigoDeLinea(Guid negocioId, Guid encargoId, Guid lineaId, Guid proveedorId, string? codigo);
}
