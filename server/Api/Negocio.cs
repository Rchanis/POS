namespace Pos;

public record Negocio(Guid Id, string Nombre);

public enum Rol { Dueno, Cajero }

public record Usuario(Guid NegocioId, Guid Id, string Nombre, Rol Rol);

/// <summary>Función opcional: parte del sistema que el Dueño enciende o apaga para su Negocio.</summary>
public enum Funcion { Encargos, Compras, CodigosDelProveedor }
