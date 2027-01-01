namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    /// <summary>Las del Viaje abierto; ninguno se cierra todavía.</summary>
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

        var (linea, resultado) = _delViaje.GetValueOrDefault((negocioId, cosa), new(cosa))
            .Con(cambio, DateTime.UtcNow, deEncargo);
        if (resultado != ResultadoDeCambio.Hecho) return resultado;
        _delViaje[(negocioId, cosa)] = linea;
        if (cambio.Marca is not null && deEncargo is EstadoDeLinea.Pendiente or EstadoDeLinea.Comprado)
        {
            var encargo = _encargos[(negocioId, cosa.EncargoId!.Value)];
            var estado = linea.Comprada ? EstadoDeLinea.Comprado : EstadoDeLinea.Pendiente;
            _encargos[(negocioId, encargo.Id)] = encargo with
            {
                Lineas = [.. encargo.Lineas.Select(l => l.Id == cosa.LineaId ? l with { Estado = estado } : l)],
            };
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
        l.Key.NegocioId == negocioId && l.Value.Comprada && !(LineaDe(negocioId, l.Key.Cosa)?.Estado.YaLlego() ?? false));
}
