using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Algo que el Negocio vende. Existencias y Costo se llevan siempre en su Unidad base.</summary>
public sealed record Producto : IDocumento
{
    public required Guid Id { get; init; }
    public required string Nombre { get; init; }
    public required UnidadMedida UnidadBase { get; init; }

    /// <summary>Precio por Unidad base, con IVA incluido.</summary>
    public decimal? Precio { get; init; }
}
