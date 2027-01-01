namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    /// <summary>Las del Viaje abierto. Las de los cerrados están en _viajesCerrados.</summary>
    private readonly Dictionary<(Guid NegocioId, Cosa Cosa), LineaDelViaje> _delViaje = [];
    private readonly HashSet<(Guid NegocioId, Guid Id)> _cambiosDeLista = [];
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId), decimal> _minimos = [];

    public Task<ResultadoDeCambio> CambiarLista(
        Guid negocioId, Guid operacionId, CambioDeLista cambio, bool soloSiEstaEncendida)
    {
        lock (_candado) return Task.FromResult(Cambiar(negocioId, operacionId, cambio, soloSiEstaEncendida));
    }

    private ResultadoDeCambio Cambiar(Guid negocioId, Guid operacionId, CambioDeLista cambio, bool soloSiEstaEncendida)
    {
        if (_cambiosDeLista.Contains((negocioId, operacionId))) return ResultadoDeCambio.Hecho;
        if (soloSiEstaEncendida && !_funciones.Contains((negocioId, Funcion.Compras))) return ResultadoDeCambio.FuncionApagada;
        var cosa = cambio.Cosa;
        var deEncargo = LineaDe(negocioId, cosa)?.Estado;
        if (cosa.ProductoId is { } producto ? !_productos.ContainsKey((negocioId, producto)) : deEncargo is null)
            return ResultadoDeCambio.NoExiste;

        // Como en PostgreSQL, el Viaje se abre con el primer cambio que sí se guarda.
        var viajeId = _viajesAbiertos.GetValueOrDefault(negocioId, Guid.NewGuid());
        var primero = _viajesCerrados.Find(v => v.NegocioId == negocioId)?.Id ?? viajeId;
        if (_viajesAbiertos.ContainsKey(negocioId) && (cambio.ViajeId ?? primero) is var suViaje && suViaje != viajeId)
        {
            var cerrada = _viajesCerrados.Find(v => v.NegocioId == negocioId && v.Id == suViaje)?.Lineas
                .GetValueOrDefault(cosa)?.Linea ?? new(cosa);
            var (alCerrar, resto) = cerrada.CambiarCerrada(cambio, TieneHabitual(negocioId, cosa));
            if (resto is null) return alCerrar;
            cambio = resto;
        }

        var (linea, resultado) = _delViaje.GetValueOrDefault((negocioId, cosa), new(cosa))
            .Con(cambio, DateTime.UtcNow, deEncargo);
        if (resultado != ResultadoDeCambio.Hecho) return resultado;
        _viajesAbiertos.TryAdd(negocioId, viajeId);
        _delViaje[(negocioId, cosa)] = linea;
        if (cambio.Marca is not null && deEncargo is EstadoDeLinea.Pendiente or EstadoDeLinea.Comprado)
        {
            var estado = linea.Comprada ? EstadoDeLinea.Comprado : EstadoDeLinea.Pendiente;
            CambiarLinea(negocioId, cosa.EncargoId!.Value, cosa.LineaId!.Value, l => l with { Estado = estado });
        }
        _cambiosDeLista.Add((negocioId, operacionId));
        return resultado;
    }

    public Task<IReadOnlyList<LineaDelViaje>> LineasDelViaje(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<LineaDelViaje>>(
                [.. _delViaje.Where(l => l.Key.NegocioId == negocioId).Select(l => l.Value)]);
    }

    public Task<int> CosasCompradas(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(ContarCompradas(negocioId));
    }

    public Task<IReadOnlyDictionary<Guid, decimal>> Minimos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyDictionary<Guid, decimal>>(
                _minimos.Where(m => m.Key.NegocioId == negocioId).ToDictionary(m => m.Key.ProductoId, m => m.Value));
    }

    public Task<bool> GuardarMinimo(Guid negocioId, Guid productoId, decimal? minimo)
    {
        lock (_candado)
        {
            if (!_productos.ContainsKey((negocioId, productoId))) return Task.FromResult(false);
            if (minimo is { } nuevo) _minimos[(negocioId, productoId)] = nuevo;
            else _minimos.Remove((negocioId, productoId));
            return Task.FromResult(true);
        }
    }

    private LineaDeEncargo? LineaDe(Guid negocioId, Cosa cosa) => cosa.EncargoId is { } encargoId
        ? _encargos.GetValueOrDefault((negocioId, encargoId))?.Lineas.FirstOrDefault(l => l.Id == cosa.LineaId)
        : null;

    private int ContarCompradas(Guid negocioId) => _delViaje.Count(l =>
        l.Key.NegocioId == negocioId && l.Value.Comprada
        && !(LineaDe(negocioId, l.Key.Cosa) is { } linea && (linea.Estado.YaLlego() || linea.EntradaNumero is not null)));
}
