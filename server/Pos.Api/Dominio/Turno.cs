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

    /// <summary>Fondo abierto menos lo que se quedó en el corte anterior, si no coincidieron.</summary>
    public decimal? DiferenciaFondo { get; init; }

    public List<MovimientoEfectivo> Movimientos { get; init; } = [];

    /// <summary>El Corte de caja; mientras sea null el Turno sigue abierto. No se edita.</summary>
    public CorteCaja? Corte { get; init; }
}

/// <summary>Entrada o Salida de efectivo de la gaveta, con su motivo.</summary>
public sealed record MovimientoEfectivo
{
    public required Guid Id { get; init; }
    public required Guid TurnoId { get; init; }
    public required string Tipo { get; init; }
    public required decimal Monto { get; init; }
    public required string Motivo { get; init; }
    public DateTimeOffset FechaHora { get; init; }
    public Guid UsuarioId { get; init; }
}

/// <summary>Corte de caja a ciegas: lo esperado, lo contado y lo que se quedó en la gaveta.</summary>
public sealed record CorteCaja
{
    public required Guid Id { get; init; }
    public required Guid TurnoId { get; init; }
    public DateTimeOffset FechaHora { get; init; }
    public Guid UsuarioId { get; init; }
    public decimal FondoInicial { get; init; }
    public required decimal Esperado { get; init; }
    public required decimal Contado { get; init; }
    public required decimal Diferencia { get; init; }
    public required decimal SeQueda { get; init; }
}

/// <summary>Una operación de la cola que ya se procesó. Hace la subida idempotente por UUID.</summary>
public sealed record OperacionRecibida : IDocumento
{
    public required Guid Id { get; init; }
    public required string Tipo { get; init; }
    public required Guid DispositivoId { get; init; }
    public required DateTimeOffset RecibidaEn { get; init; }
}
