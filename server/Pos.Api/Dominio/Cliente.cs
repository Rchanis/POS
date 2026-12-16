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

    /// <summary>Límite de Fiado opcional.</summary>
    public decimal? LimiteFiado { get; init; }

    public bool Activo { get; init; } = true;

    /// <summary>Lo que debe. Negativo es Saldo a favor.</summary>
    public decimal Saldo { get; init; }

    /// <summary>Cuándo se calculó el Saldo, para que la Caja sin conexión muestre "Saldo al 15/12 6:40 AM".</summary>
    public DateTimeOffset? SaldoAl { get; init; }
}

/// <summary>Un aviso para el Dueño que dejó la sincronización (Existencias negativas, Cliente sobre su Límite…).</summary>
public sealed record AvisoGuardado : IDocumento
{
    public required Guid Id { get; init; }
    public required string Codigo { get; init; }
    public required string Mensaje { get; init; }
    public required DateTimeOffset Fecha { get; init; }
}

/// <summary>Un movimiento de la cuenta de un Cliente (Fiado, Abono…), con el Saldo después.</summary>
public sealed record MovimientoDeCuenta : IDocumento
{
    public required Guid Id { get; init; }
    public required Guid ClienteId { get; init; }

    /// <summary>"fiado", "abono"…</summary>
    public required string Tipo { get; init; }

    /// <summary>Positivo sube el Saldo; negativo lo baja.</summary>
    public required decimal Monto { get; init; }

    public required decimal SaldoDespues { get; init; }
    public Guid? ReferenciaId { get; init; }
    public string? Numero { get; init; }

    /// <summary>Con qué se pagó un Abono.</summary>
    public string? Metodo { get; init; }

    public required DateTimeOffset FechaHora { get; init; }
}
