namespace Pos.Repositorio;

/// <summary>Entregas de Encargos y Fiado. Lo que devuelve texto dice por qué no se guardó, o nulo.</summary>
public partial interface IRepositorio
{
    /// <summary>
    /// Todo junto, con el Encargo y su Cliente bloqueados: la Venta como la deja Venta.Completar, sus líneas Entregadas, el
    /// Saldo y lo que se devolvió. También "encargo_desconocido" o "numero_repetido". Repetir el id no cambia nada.
    /// </summary>
    Task<string?> CrearVenta(Venta venta, bool yaPaso);

    /// <summary>
    /// "encargo_desconocido" o, con <paramref name="soloSiSobra"/>, "devolucion_de_mas" si pasa de lo que sobra.
    /// Repetir el id no cambia nada.
    /// </summary>
    Task<string?> DevolverAnticipo(AnticipoDevuelto devuelto, bool soloSiSobra);

    /// <summary>Falso: no hay un Cliente así.</summary>
    Task<bool> CambiarFiado(Guid negocioId, Guid clienteId, bool puedeFiar, decimal? limite);

    /// <summary>Verdadero: no se puede pasar del Límite de Fiado; falso: solo se avisa.</summary>
    Task<bool> LimiteBloquea(Guid negocioId);
    Task GuardarLimiteBloquea(Guid negocioId, bool bloquea);
}
