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

    /// <summary>Cómo muestra los Productos esta Caja; solo las Cajas lo tienen.</summary>
    public DisenoCaja? Diseno { get; init; }

    /// <summary>La última vez que la Caja bajó del servidor, y cuánto le quedaba en la cola sin subir.</summary>
    public DateTimeOffset? UltimaSincronizacion { get; init; }
    public int PendientesSinSubir { get; init; }

    /// <summary>El último Ticket que subió esta Caja.</summary>
    public string? UltimoTicket { get; init; }

    /// <summary>
    /// Dado de baja (perdido o reemplazado): todavía puede subir lo pendiente, que queda marcado, pero al bajar recibe la
    /// orden de borrar sus datos.
    /// </summary>
    public DateTimeOffset? DadoDeBajaEn { get; init; }

    /// <summary>La Caja nueva que la reemplazó, si fue con Reemplazar Caja.</summary>
    public Guid? ReemplazadaPor { get; init; }
}

public enum TipoDiseno
{
    Botones,
    Lista,
}

public enum TamanoBoton
{
    Chico,
    Mediano,
    Grande,
}

/// <summary>El Diseño de caja: Botones con foto (tamaño, orden) o Lista con buscador (con o sin Existencias).</summary>
public sealed record DisenoCaja
{
    public TipoDiseno Tipo { get; init; } = TipoDiseno.Botones;
    public TamanoBoton Tamano { get; init; } = TamanoBoton.Mediano;
    public bool MostrarExistencias { get; init; }

    /// <summary>Orden de los botones, como lo arrastró el Dueño. Los que no están van al final.</summary>
    public List<Guid> Orden { get; init; } = [];
}
