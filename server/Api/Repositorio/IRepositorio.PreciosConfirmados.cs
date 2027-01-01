namespace Pos.Repositorio;

/// <summary>Salen de aquí aunque los Códigos del proveedor estén apagados: quien responde decide si van.</summary>
public partial interface IRepositorio
{
    /// <summary>
    /// No cambia el Costo, el último precio ni los Proveedores del Producto. Falso: no existe, o es una línea de Encargo de
    /// un Producto y el precio va en el Producto.
    /// </summary>
    Task<bool> ConfirmarPrecio(Guid negocioId, PrecioConfirmado confirmado);
    /// <summary>Todos, en el orden en que se confirmaron.</summary>
    Task<IReadOnlyList<PrecioConfirmado>> PreciosConfirmados(Guid negocioId);
}
