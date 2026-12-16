namespace Pos.Api.Dominio;

/// <summary>La empresa que contrata el SaaS. Todo recurso de la API cuelga de un Negocio.</summary>
public sealed record Negocio(Guid Id, string Nombre);

public enum Rol
{
    Dueno,
    Cajero,
}

/// <summary>Persona que entra en nombre de un Negocio, como Dueño o Cajero.</summary>
public sealed record Usuario(Guid Id, Guid NegocioId, string Nombre, string Correo, string HashContrasena, Rol Rol);

/// <summary>Sesión abierta por un Usuario; el token viaja como Bearer.</summary>
public sealed record Sesion(string Token, Guid UsuarioId, Guid NegocioId, Rol Rol);
