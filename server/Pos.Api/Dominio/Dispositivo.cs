using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

public enum TipoDispositivo
{
    Caja,
    SoloAdministrar,
}

/// <summary>
/// Un dispositivo registrado del Negocio. Solo la Caja tiene serie de Tickets ("C1").
/// El token del dispositivo se guarda como hash.
/// </summary>
public sealed record Dispositivo : IDocumento
{
    public required Guid Id { get; init; }
    public required TipoDispositivo Tipo { get; init; }
    public required string Nombre { get; init; }
    public string? Serie { get; init; }
    public required string HashToken { get; init; }
}
