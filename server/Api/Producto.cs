namespace Pos;

/// <summary>Algo que el Negocio vende. Lo ven todos sus Usuarios: aquí no va el Costo.</summary>
public record Producto(Guid NegocioId, Guid Id, string Nombre, decimal Precio);
