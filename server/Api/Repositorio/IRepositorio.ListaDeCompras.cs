namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>
    /// Aplica un cambio al Viaje abierto, y lo abre si no hay. Repetir la misma operación no hace nada.
    /// Marcar o quitar una línea de Encargo la mueve entre Pendiente y Comprado; si ya está en otro estado no la toca.
    /// Se bloquea en este orden: el Negocio, el Viaje y el Encargo.
    /// </summary>
    Task<ResultadoDeCambio> CambiarLista(Guid negocioId, Guid operacionId, CambioDeLista cambio, bool soloSiEstaEncendida);
    /// <summary>Las del Viaje abierto.</summary>
    Task<IReadOnlyList<LineaDelViaje>> LineasDelViaje(Guid negocioId);
    /// <summary>Lo comprado que todavía no llega a la tienda.</summary>
    Task<int> CosasCompradas(Guid negocioId);

    /// <summary>Por Producto; los que no tienen no salen.</summary>
    Task<IReadOnlyDictionary<Guid, decimal>> Minimos(Guid negocioId);
    /// <summary>Con nulo lo quita. Falso: no existe el Producto.</summary>
    Task<bool> GuardarMinimo(Guid negocioId, Guid productoId, decimal? minimo);
}
