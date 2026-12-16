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

    /// <summary>Abonos de Fiado recibidos en el Turno; los de efectivo suman al esperado del corte.</summary>
    public List<Abono> Abonos { get; init; } = [];

    /// <summary>Devoluciones hechas en este Turno (de Ventas de cualquier Turno); las de efectivo restan al esperado.</summary>
    public List<Devolucion> Devoluciones { get; init; } = [];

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

    /// <summary>Lo cobrado por método (sin el Fiado, que no es dinero).</summary>
    public List<TotalDeMetodo> PorMetodo { get; init; } = [];

    /// <summary>Abonos de Fiado del Turno, por método; los de efectivo ya están en el esperado.</summary>
    public List<TotalDeMetodo> AbonosDeFiado { get; init; } = [];

    /// <summary>Lo que se vendió al Fiado en el Turno; no suma al dinero.</summary>
    public decimal VendidoAlFiado { get; init; }

    /// <summary>Devoluciones del Turno por método; las de efectivo ya restaron al esperado.</summary>
    public List<TotalDeMetodo> Devoluciones { get; init; } = [];

    public List<string> VentasConComprobantePendiente { get; init; } = [];
}

public sealed record TotalDeMetodo(string Metodo, decimal Total, int Operaciones);

/// <summary>Un Abono a la cuenta de un Cliente, con su número en la serie de la Caja.</summary>
public sealed record Abono
{
    public required Guid Id { get; init; }
    public required Guid TurnoId { get; init; }
    public required Guid ClienteId { get; init; }
    public required decimal Monto { get; init; }
    public required string Metodo { get; init; }
    public string? Numero { get; init; }
    public decimal? SaldoAnterior { get; init; }
    public decimal? SaldoNuevo { get; init; }
    public Guid UsuarioId { get; init; }
    public string? UsuarioNombre { get; init; }
    public DateTimeOffset FechaHora { get; init; }
}

/// <summary>Una operación de la cola que ya se procesó. Hace la subida idempotente por UUID.</summary>
public sealed record OperacionRecibida : IDocumento
{
    public required Guid Id { get; init; }
    public required string Tipo { get; init; }
    public required Guid DispositivoId { get; init; }
    public required DateTimeOffset RecibidaEn { get; init; }
}
