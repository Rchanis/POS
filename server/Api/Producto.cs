namespace Pos;

/// <summary>
/// Algo que el Negocio vende. Lo ven todos sus Usuarios: aquí no va el Costo. PorCompletar: se creó solo con lo
/// indispensable y falta terminarlo.
/// </summary>
public record Producto(Guid NegocioId, Guid Id, string Nombre, decimal Precio, bool PorCompletar = false);
