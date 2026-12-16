using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Un Cliente del Negocio. Nombre y teléfono obligatorios; NIT o CUI y nota opcionales.</summary>
public sealed record Cliente : IDocumento
{
    public required Guid Id { get; init; }
    public required string Nombre { get; init; }

    /// <summary>Solo dígitos, para encontrar repetidos aunque se escriban con espacios o guiones.</summary>
    public required string Telefono { get; init; }

    public string? NitCui { get; init; }
    public string? Nota { get; init; }

    /// <summary>Solo el Dueño lo activa (ticket 25).</summary>
    public bool PuedeFiar { get; init; }

    public bool Activo { get; init; } = true;
}
