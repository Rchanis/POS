namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid Id), SalidaDeEfectivo> _salidas = [];
    private readonly Dictionary<(Guid NegocioId, Guid Id), (Gasto Gasto, bool Quitado)> _gastos = [];

    public Task<bool> GuardarSalida(SalidaDeEfectivo salida)
    {
        lock (_candado)
        {
            if (ElViaje(salida.NegocioId, salida.ViajeId) is not { } viajeId) return Task.FromResult(false);
            _salidas.TryAdd((salida.NegocioId, salida.Id), salida with { ViajeId = viajeId });
            return Task.FromResult(true);
        }
    }

    public Task<bool> GuardarGasto(Gasto gasto)
    {
        lock (_candado)
        {
            if (ElViaje(gasto.NegocioId, gasto.ViajeId) is not { } viajeId) return Task.FromResult(false);
            _gastos.TryAdd((gasto.NegocioId, gasto.Id), (gasto with { ViajeId = viajeId }, false));
            return Task.FromResult(true);
        }
    }

    public Task<bool> QuitarGasto(Guid negocioId, Guid gastoId, DateTime en)
    {
        lock (_candado)
        {
            if (!_gastos.TryGetValue((negocioId, gastoId), out var guardado)) return Task.FromResult(false);
            _gastos[(negocioId, gastoId)] = guardado with { Quitado = true };
            return Task.FromResult(true);
        }
    }

    public Task<DineroDelViaje> DineroDelViaje(Guid negocioId, Guid viajeId)
    {
        lock (_candado) return Task.FromResult(Dinero(negocioId, viajeId));
    }

    public Task<IReadOnlyList<ViajeAnterior>> ViajesAnteriores(Guid negocioId, int cuantos)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<ViajeAnterior>>(
            [
                .. Enumerable.Reverse(_viajesCerrados).Where(v => v.NegocioId == negocioId).OrderByDescending(v => v.LlegoEl)
                    .Take(cuantos).Select(v => new ViajeAnterior(v.Id, v.LlegoEl, LoRecibido(v), Dinero(negocioId, v.Id))),
            ]);
    }

    private DineroDelViaje Dinero(Guid negocioId, Guid viajeId) => new(
        [.. _salidas.Values.Where(s => s.NegocioId == negocioId && s.ViajeId == viajeId).OrderBy(s => s.En)],
        [.. _gastos.Values.Where(g => g.Gasto.NegocioId == negocioId && g.Gasto.ViajeId == viajeId && !g.Quitado)
            .Select(g => g.Gasto).OrderBy(g => g.En)]);

    /// <summary>El que se nombra o, si no se nombra, el primero. Nulo: no existe.</summary>
    private Guid? ElViaje(Guid negocioId, Guid? viajeId)
    {
        if (!_viajesAbiertos.TryGetValue(negocioId, out var abierto) && viajeId is null)
            _viajesAbiertos[negocioId] = abierto = Guid.NewGuid();
        var cerrados = _viajesCerrados.Where(v => v.NegocioId == negocioId).Select(v => v.Id).ToList();
        if (viajeId is null) return cerrados.Count > 0 ? cerrados[0] : abierto;
        return viajeId == abierto || cerrados.Contains(viajeId.Value) ? viajeId : null;
    }
}
