namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>
    /// Devuelve el Cliente guardado. Si otro ya tiene ese teléfono devuelve ese otro y no guarda nada, salvo con
    /// <paramref name="aunqueSeRepita"/>. Repetir el id no cambia nada.
    /// </summary>
    Task<Cliente> CrearCliente(Cliente cliente, bool aunqueSeRepita);
    /// <summary>Por nombre.</summary>
    Task<IReadOnlyList<Cliente>> Clientes(Guid negocioId);

    /// <summary>Si ya existe, no cambia nada.</summary>
    Task GuardarFoto(Foto foto);
    Task<Foto?> Foto(Guid negocioId, Guid fotoId);

    /// <summary>
    /// Si el id ya existe, no cambia nada. Falso: la Función Encargos está apagada y se pidió revisarla;
    /// se revisa junto con guardar, para que nadie la apague en medio.
    /// </summary>
    Task<bool> CrearEncargo(Encargo encargo, bool soloSiEstaEncendida);
    /// <summary>Del más nuevo al más viejo, con el historial de precios de cada línea.</summary>
    Task<IReadOnlyList<Encargo>> Encargos(Guid negocioId);
    Task<int> EncargosAbiertos(Guid negocioId);
    /// <summary>
    /// Cambia el precio y lo deja en el historial; si ya tiene ese precio no hace nada. <paramref name="antes"/> es el que
    /// vio quien decidió: si ya es otro, no lo cambia. Con nulo no se revisa.
    /// Todo lo que cambie un Encargo bloquea primero la fila del Encargo, para que no se crucen dos cambios.
    /// </summary>
    Task<ResultadoDePrecio> CambiarPrecio(
        Guid negocioId, Guid encargoId, Guid lineaId, decimal precio, decimal? antes, Guid usuarioId, DateTime en);

    /// <summary>
    /// Pasa a Tienda una línea Pendiente o Comprado: queda apartada para su Cliente y no toca Existencias.
    /// Si ya estaba en Tienda no cambia nada. Falso: no hay una línea abierta así.
    /// </summary>
    Task<bool> MarcarLlego(Guid negocioId, Guid encargoId, Guid lineaId);

    /// <summary>Lo que se suma al costo para sugerir el precio de venta.</summary>
    Task<decimal> PorcentajeSugerido(Guid negocioId);
    Task GuardarPorcentajeSugerido(Guid negocioId, decimal porcentaje);
}
