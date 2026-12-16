using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>
/// Un Conteo parcial de inventario. Se cuenta sin detener la venta: cada línea guarda las Existencias del momento
/// en que se contó, y la diferencia se calcula contra ellas.
/// </summary>
public sealed record Conteo : IDocumento
{
    public required Guid Id { get; init; }

    /// <summary>"abierto" o "aplicado" (cuando todas sus líneas contadas se aplicaron).</summary>
    public string Estado { get; init; } = "abierto";

    public required Guid CreadoPor { get; init; }
    public required DateTimeOffset CreadoEn { get; init; }

    /// <summary>La Programación que lo pidió, si vino de una (ticket 35).</summary>
    public Guid? ProgramacionId { get; init; }

    public List<LineaDeConteo> Lineas { get; init; } = [];
}

public sealed record LineaDeConteo
{
    public required Guid ProductoId { get; init; }
    public required string Nombre { get; init; }
    public required string Unidad { get; init; }

    /// <summary>Lo contado, en Unidad base. null mientras no se cuente.</summary>
    public decimal? Contado { get; init; }

    public decimal? ExistenciasAlContar { get; init; }
    public Guid? ContadoPor { get; init; }
    public DateTimeOffset? ContadoEn { get; init; }

    /// <summary>El Cajero lo mandó a revisar al Dueño.</summary>
    public bool EnRevision { get; init; }

    public bool Aplicada { get; init; }
}
