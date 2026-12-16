using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Un Turno de una Caja, desde su apertura con el Fondo inicial hasta su Corte de caja.</summary>
public sealed record Turno : IDocumento
{
    public required Guid Id { get; init; }
    public Guid CajaId { get; init; }
    public required DateTimeOffset AbiertoEn { get; init; }
    public Guid AbiertoPor { get; init; }
    public required decimal FondoInicial { get; init; }
}

/// <summary>Una operación de la cola que ya se procesó. Hace la subida idempotente por UUID.</summary>
public sealed record OperacionRecibida : IDocumento
{
    public required Guid Id { get; init; }
    public required string Tipo { get; init; }
    public required Guid DispositivoId { get; init; }
    public required DateTimeOffset RecibidaEn { get; init; }
}
