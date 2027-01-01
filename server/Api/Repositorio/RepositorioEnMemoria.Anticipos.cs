namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid Id), Caja> _cajas = [];
    private readonly Dictionary<(Guid NegocioId, Guid Id), Turno> _turnos = [];
    private readonly HashSet<(Guid NegocioId, string Numero)> _documentos = [];
    private readonly HashSet<(Guid NegocioId, MetodoDePago Metodo)> _conComprobante = [];

    public Task<Caja> RegistrarCaja(Guid negocioId, Guid id)
    {
        lock (_candado)
        {
            if (!_cajas.TryGetValue((negocioId, id), out var caja))
            {
                var numero = _cajas.Keys.Count(c => c.NegocioId == negocioId) + 1;
                _cajas[(negocioId, id)] = caja = new(negocioId, id, $"Caja {numero}", $"C{numero}");
            }
            return Task.FromResult(caja);
        }
    }

    public Task<string?> AbrirTurno(Turno turno)
    {
        lock (_candado)
        {
            if (_turnos.ContainsKey((turno.NegocioId, turno.Id))) return Task.FromResult<string?>(null);
            if (!_cajas.TryGetValue((turno.NegocioId, turno.CajaId), out var caja))
                return Task.FromResult<string?>("caja_desconocida");
            if (_turnos.Values.Any(t => t.NegocioId == turno.NegocioId && t.CajaId == turno.CajaId && t.Corte is null))
                return Task.FromResult<string?>("turno_abierto");
            _turnos[(turno.NegocioId, turno.Id)] = turno with { Serie = caja.Serie };
            return Task.FromResult<string?>(null);
        }
    }

    public Task<Turno?> Turno(Guid negocioId, Guid turnoId)
    {
        lock (_candado) return Task.FromResult(_turnos.GetValueOrDefault((negocioId, turnoId)));
    }

    public Task<bool> Cortar(Guid negocioId, Guid turnoId, CorteDeCaja corte)
    {
        lock (_candado)
        {
            if (!_turnos.TryGetValue((negocioId, turnoId), out var turno)) return Task.FromResult(false);
            _turnos[(negocioId, turnoId)] = turno with { Corte = turno.Corte ?? corte };
            return Task.FromResult(true);
        }
    }

    public Task<string?> CrearAnticipo(Anticipo anticipo, bool soloSiCabe)
    {
        lock (_candado)
        {
            var llave = (anticipo.NegocioId, anticipo.EncargoId);
            if (_encargos.Any(e => e.Key.NegocioId == anticipo.NegocioId && e.Value.Anticipos.Any(a => a.Id == anticipo.Id)))
                return Task.FromResult<string?>(null);
            if (!_encargos.TryGetValue(llave, out var encargo)) return Task.FromResult<string?>("encargo_desconocido");
            if (soloSiCabe && anticipo.Monto > encargo.Falta) return Task.FromResult<string?>("anticipo_de_mas");
            var conSaldo = anticipo.Metodo == MetodoDePago.SaldoAFavor;
            if (conSaldo && anticipo.Monto > _clientes[(anticipo.NegocioId, encargo.ClienteId)].AFavor)
                return Task.FromResult<string?>("saldo_a_favor_no_alcanza");
            if (soloSiCabe) anticipo = anticipo with { Total = encargo.PorEntregar, Dejado = encargo.Dejado + anticipo.Monto };
            if (!_documentos.Add((anticipo.NegocioId, anticipo.Numero))) return Task.FromResult<string?>("numero_repetido");
            if (conSaldo) MoverSaldo(anticipo.NegocioId, encargo.ClienteId, anticipo.Monto);
            var usuario = _usuarios.Find(u => u.NegocioId == anticipo.NegocioId && u.Id == anticipo.RecibidoPor)!;
            _encargos[llave] = encargo with
            {
                Anticipos = [.. encargo.Anticipos.Append(anticipo with { Usuario = usuario.Nombre }).OrderBy(a => a.RecibidoEn)],
            };
            return Task.FromResult<string?>(null);
        }
    }

    public Task<IReadOnlyList<MetodoDePago>> MetodosConComprobante(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<MetodoDePago>>(
                [.. _conComprobante.Where(m => m.NegocioId == negocioId).Select(m => m.Metodo).Order()]);
    }

    public Task PedirComprobante(Guid negocioId, MetodoDePago metodo, bool pedir)
    {
        lock (_candado)
        {
            if (pedir) _conComprobante.Add((negocioId, metodo));
            else _conComprobante.Remove((negocioId, metodo));
            return Task.CompletedTask;
        }
    }
}
