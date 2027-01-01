namespace Pos.Repositorio;

/// <summary>Cajas, Turnos y Anticipos. Lo que devuelve texto dice por qué no se guardó, o nulo.</summary>
public partial interface IRepositorio
{
    /// <summary>La siguiente "Caja N" con serie "CN" del Negocio. Repetir el id devuelve la misma.</summary>
    Task<Caja> RegistrarCaja(Guid negocioId, Guid id);

    /// <summary>"caja_desconocida" o "turno_abierto". Repetir el id no cambia nada, tampoco si ya se cortó.</summary>
    Task<string?> AbrirTurno(Turno turno);
    /// <summary>Con la serie de su Caja y su Corte.</summary>
    Task<Turno?> Turno(Guid negocioId, Guid turnoId);
    /// <summary>Si ya se cortó, no cambia nada. Falso: no hay un Turno así.</summary>
    Task<bool> Cortar(Guid negocioId, Guid turnoId, CorteDeCaja corte);

    /// <summary>
    /// "encargo_desconocido", "numero_repetido" o, con <paramref name="soloSiCabe"/>, "anticipo_de_mas" cuando pasa de lo
    /// que falta; se revisa con el Encargo bloqueado, y su total y lo dejado son los de ese momento. Repetir el id no
    /// cambia nada.
    /// </summary>
    Task<string?> CrearAnticipo(Anticipo anticipo, bool soloSiCabe);

    /// <summary>Para los que el Dueño pide Comprobante de pago, en orden.</summary>
    Task<IReadOnlyList<MetodoDePago>> MetodosConComprobante(Guid negocioId);
    Task PedirComprobante(Guid negocioId, MetodoDePago metodo, bool pedir);
}
