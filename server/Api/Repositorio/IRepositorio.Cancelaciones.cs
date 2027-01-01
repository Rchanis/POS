namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>
    /// Todo junto: las líneas abiertas quedan Canceladas, lo que estaba en la tienda entra a Existencias en una Entrada con
    /// el id de la Cancelación, y lo dejado va a donde dice. Devuelve por qué no se guardó, o nulo: "encargo_desconocido" o
    /// lo que diga CancelacionPedida.Revisar. Repetir el id no cambia nada.
    /// Se bloquea en este orden: el Negocio, el Viaje abierto, el Encargo y su Cliente.
    /// </summary>
    Task<string?> Cancelar(CancelacionPedida pedida);
}
