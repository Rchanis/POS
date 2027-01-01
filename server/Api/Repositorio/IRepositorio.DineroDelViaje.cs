namespace Pos.Repositorio;

/// <summary>El efectivo que sale de una Caja para un Viaje, y los gastos de ese Viaje.</summary>
public partial interface IRepositorio
{
    /// <summary>
    /// En el Viaje que nombra, abierto o ya cerrado, y en su Turno aunque ya se haya cortado. Sin ViajeId es del primero, y
    /// lo abre si no hay ninguno. Repetir el id no cambia nada. Falso: no hay un Viaje así.
    /// </summary>
    Task<bool> GuardarSalida(SalidaDeEfectivo salida);
    /// <summary>Igual. Uno quitado no vuelve al repetirlo.</summary>
    Task<bool> GuardarGasto(Gasto gasto);
    /// <summary>Falso: no hay un gasto así.</summary>
    Task<bool> QuitarGasto(Guid negocioId, Guid gastoId, DateTime en);

    Task<DineroDelViaje> DineroDelViaje(Guid negocioId, Guid viajeId);
    /// <summary>Los cerrados, del que llegó más tarde al más viejo.</summary>
    Task<IReadOnlyList<ViajeAnterior>> ViajesAnteriores(Guid negocioId, int cuantos);
}
