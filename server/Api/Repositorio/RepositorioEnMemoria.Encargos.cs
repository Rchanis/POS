namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid Id), Cliente> _clientes = [];
    private readonly Dictionary<(Guid NegocioId, Guid Id), Foto> _fotos = [];
    private readonly Dictionary<(Guid NegocioId, Guid Id), Encargo> _encargos = [];
    private readonly Dictionary<Guid, decimal> _porcentajes = [];

    public Task<Cliente> CrearCliente(Cliente cliente, bool aunqueSeRepita)
    {
        lock (_candado)
        {
            if (_clientes.TryGetValue((cliente.NegocioId, cliente.Id), out var guardado)) return Task.FromResult(guardado);
            var mismo = _clientes.Values.FirstOrDefault(
                c => c.NegocioId == cliente.NegocioId && c.TelefonoClave == cliente.TelefonoClave);
            if (mismo is not null && !aunqueSeRepita) return Task.FromResult(mismo);
            _clientes[(cliente.NegocioId, cliente.Id)] = cliente;
            return Task.FromResult(cliente);
        }
    }

    public Task<IReadOnlyList<Cliente>> Clientes(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Cliente>>(
                [.. _clientes.Values.Where(c => c.NegocioId == negocioId).OrderBy(c => c.Nombre, StringComparer.Ordinal)]);
    }

    public Task GuardarFoto(Foto foto)
    {
        lock (_candado)
        {
            _fotos.TryAdd((foto.NegocioId, foto.Id), foto);
            return Task.CompletedTask;
        }
    }

    public Task<Foto?> Foto(Guid negocioId, Guid fotoId)
    {
        lock (_candado) return Task.FromResult(_fotos.GetValueOrDefault((negocioId, fotoId)));
    }

    public Task<bool> CrearEncargo(Encargo encargo, bool soloSiEstaEncendida)
    {
        lock (_candado)
        {
            var llave = (encargo.NegocioId, encargo.Id);
            if (_encargos.ContainsKey(llave)) return Task.FromResult(true);
            if (soloSiEstaEncendida && !_funciones.Contains((encargo.NegocioId, Funcion.Encargos)))
                return Task.FromResult(false);
            _encargos[llave] = encargo;
            return Task.FromResult(true);
        }
    }

    public Task<IReadOnlyList<Encargo>> Encargos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Encargo>>(
                [.. _encargos.Values.Where(e => e.NegocioId == negocioId).OrderByDescending(e => e.AnotadoEn)]);
    }

    public Task<int> EncargosAbiertos(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(ContarAbiertos(negocioId));
    }

    public Task<ResultadoDePrecio> CambiarPrecio(
        Guid negocioId, Guid encargoId, Guid lineaId, decimal precio, decimal? antes, Guid usuarioId, DateTime en)
    {
        lock (_candado)
        {
            var encargo = _encargos.GetValueOrDefault((negocioId, encargoId));
            var linea = encargo?.Lineas.FirstOrDefault(l => l.Id == lineaId);
            if (linea is null || !linea.Estado.Abierta()) return Task.FromResult(ResultadoDePrecio.LineaCerrada);
            if (linea.Precio == precio) return Task.FromResult(ResultadoDePrecio.Hecho);
            if (antes is not null && antes != linea.Precio) return Task.FromResult(ResultadoDePrecio.YaCambio);
            var usuario = _usuarios.Find(u => u.NegocioId == negocioId && u.Id == usuarioId)!;
            var nueva = linea with
            {
                Precio = precio,
                Cambios = [.. linea.Cambios, new(usuario.Nombre, en, linea.Precio, precio)],
            };
            _encargos[(negocioId, encargoId)] =
                encargo! with { Lineas = [.. encargo.Lineas.Select(l => l.Id == lineaId ? nueva : l)] };
            return Task.FromResult(ResultadoDePrecio.Hecho);
        }
    }

    public Task<bool> MarcarLlego(Guid negocioId, Guid encargoId, Guid lineaId)
    {
        lock (_candado)
        {
            if (LineaDe(negocioId, Cosa.DeEncargo(encargoId, lineaId))?.Estado.Abierta() != true) return Task.FromResult(false);
            CambiarLinea(negocioId, encargoId, lineaId, l => l with { Estado = EstadoDeLinea.Tienda });
            return Task.FromResult(true);
        }
    }

    private void CambiarLinea(Guid negocioId, Guid encargoId, Guid lineaId, Func<LineaDeEncargo, LineaDeEncargo> cambio)
    {
        var encargo = _encargos[(negocioId, encargoId)];
        _encargos[(negocioId, encargoId)] =
            encargo with { Lineas = [.. encargo.Lineas.Select(l => l.Id == lineaId ? cambio(l) : l)] };
    }

    public Task<decimal> PorcentajeSugerido(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult(_porcentajes.GetValueOrDefault(negocioId, Encargo.PorcentajeSugeridoInicial));
    }

    public Task GuardarPorcentajeSugerido(Guid negocioId, decimal porcentaje)
    {
        lock (_candado)
        {
            _porcentajes[negocioId] = porcentaje;
            return Task.CompletedTask;
        }
    }

    private int ContarAbiertos(Guid negocioId) =>
        _encargos.Values.Count(e => e.NegocioId == negocioId && e.Lineas.Any(l => l.Estado.Abierta()));
}
