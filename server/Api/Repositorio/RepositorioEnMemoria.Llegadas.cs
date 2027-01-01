namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private record ViajeCerrado(Guid NegocioId, Guid Id, string Visto, DateOnly LlegoEl, Dictionary<Cosa, LineaCerrada> Lineas,
        IReadOnlyList<CosaPorLlegar> Recibido);

    /// <summary>EntradaNumero es su línea en la Entrada del Viaje; nulo si no entró a Existencias con él. ParaLaTienda: o ya había entrado al cancelar.</summary>
    private record LineaCerrada(LineaDelViaje Linea, int? EntradaNumero, bool ParaLaTienda);

    private readonly Dictionary<Guid, Guid> _viajesAbiertos = [];
    /// <summary>En el orden en que se cerraron.</summary>
    private readonly List<ViajeCerrado> _viajesCerrados = [];

    public Task<Guid?> ViajeAbierto(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<Guid?>(_viajesAbiertos.TryGetValue(negocioId, out var id) ? id : null);
    }

    public Task<PorLlegar> PorLlegar(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(LeerPorLlegar(negocioId));
    }

    private PorLlegar LeerPorLlegar(Guid negocioId)
    {
        if (!_viajesAbiertos.TryGetValue(negocioId, out var viajeId)) return new(null, []);
        var cosas = new List<CosaPorLlegar>();
        var confirmados = _funciones.Contains((negocioId, Funcion.CodigosDelProveedor)) ? LeerConfirmados(negocioId) : [];
        decimal? AlComprar(LineaDelViaje linea) => PrecioConfirmado.AlComprar(
            confirmados, DondeSeConfirma(negocioId, linea.Cosa), linea.Marca!.ProveedorId, linea.CompradoEn);
        foreach (var ((negocio, cosa), delViaje) in _delViaje)
        {
            if (negocio != negocioId || !delViaje.Comprada) continue;
            var marca = delViaje.Marca!;
            if (LineaDe(negocioId, cosa) is { } linea)
            {
                var precioDeVenta = linea.Estado == EstadoDeLinea.Cancelado && linea.ProductoId is { } suyo
                    ? _productos[(negocioId, suyo)].Precio : linea.Precio;
                cosas.Add(new CosaPorLlegar(cosa, linea.ProductoId, linea.Descripcion, linea.Cantidad, precioDeVenta,
                        marca.ProveedorId, marca.Precio, CosaPorLlegar.DestinoDe(linea.Estado, linea.EntradaNumero is not null))
                    .ComparadaCon(AlComprar(delViaje), UltimoPrecio(negocioId, linea.ProductoId, marca.ProveedorId), linea.CostoEstimado));
                continue;
            }
            var producto = _productos[(negocioId, cosa.ProductoId!.Value)];
            cosas.Add(new CosaPorLlegar(cosa, producto.Id, producto.Nombre, marca.Cantidad!.Value, producto.Precio,
                    marca.ProveedorId, marca.Precio, Destino.Existencias)
                .ComparadaCon(AlComprar(delViaje), UltimoPrecio(negocioId, producto.Id, marca.ProveedorId), null));
        }
        return new(viajeId, [.. cosas.OrderBy(c => c.Nombre, StringComparer.Ordinal)]);
    }

    private bool TieneHabitual(Guid negocioId, Cosa cosa) =>
        (cosa.ProductoId ?? LineaDe(negocioId, cosa)?.ProductoId) is { } productoId
        && _habituales.ContainsKey((negocioId, productoId));

    private decimal? UltimoPrecio(Guid negocioId, Guid? productoId, Guid? proveedorId) =>
        productoId is { } producto && proveedorId is { } proveedor
            ? _proveedoresDeProductos.GetValueOrDefault((negocioId, producto, proveedor))?.Precio : null;

    public Task<IReadOnlyList<CosaRecibida>> Recibido(Guid negocioId, Guid viajeId)
    {
        lock (_candado)
        {
            var viaje = _viajesCerrados.Find(v => v.NegocioId == negocioId && v.Id == viajeId);
            return Task.FromResult(viaje is null ? [] : LoRecibido(viaje));
        }
    }

    private static IReadOnlyList<CosaRecibida> LoRecibido(ViajeCerrado viaje) =>
    [
        .. viaje.Recibido.Select(c => new CosaRecibida(c.Cosa, c.Nombre,
            viaje.Lineas[c.Cosa].ParaLaTienda, c.Cantidad,
            viaje.Lineas[c.Cosa].Linea.Marca!.Precio, c.PrecioDeVenta, c.PrecioAnterior, c.Referencia)),
    ];

    public Task<ResultadoDeLlegada> CerrarViaje(
        Guid negocioId, Guid viajeId, string visto, DateOnly fecha, Guid usuarioId)
    {
        lock (_candado) return Task.FromResult(Cerrar(negocioId, viajeId, visto, fecha, usuarioId));
    }

    private ResultadoDeLlegada Cerrar(Guid negocioId, Guid viajeId, string visto, DateOnly fecha, Guid usuarioId)
    {
        if (_viajesCerrados.Find(v => v.NegocioId == negocioId && v.Id == viajeId) is { } cerrado)
            return cerrado.Visto == visto ? ResultadoDeLlegada.Hecho : ResultadoDeLlegada.YaCerrado;
        var porLlegar = LeerPorLlegar(negocioId);
        if (porLlegar.ViajeId != viajeId) return ResultadoDeLlegada.NoExiste;
        if (porLlegar.Huella != visto) return ResultadoDeLlegada.Cambio;
        if (porLlegar.Cosas.Count == 0) return ResultadoDeLlegada.NadaEnCamino;

        var llegada = Llegada.De(negocioId, porLlegar, fecha, usuarioId);
        // Lo que puede fallar va primero: aquí nada se deshace.
        foreach (var producto in llegada.Nuevos) _productos.Add((negocioId, producto.Id), producto);
        if (llegada.Entrada is { } entrada && !Registrar(entrada))
        {
            foreach (var producto in llegada.Nuevos) _productos.Remove((negocioId, producto.Id));
            throw new InvalidOperationException("Ya hay una Entrada con el id de este Viaje.");
        }
        foreach (var cosa in llegada.DeEncargos)
        {
            if (cosa.Costo is { } costo && LineaDe(negocioId, cosa.Cosa)?.EntradaNumero is { } numeroDeEntrada)
                CompletarDeEntrada(negocioId, _encargos[(negocioId, cosa.Cosa.EncargoId!.Value)].Cancelacion!.Id, numeroDeEntrada, costo);
            CambiarLinea(negocioId, cosa.Cosa.EncargoId!.Value, cosa.Cosa.LineaId!.Value, l => l with
            {
                Estado = cosa.Destino == Destino.Apartado ? EstadoDeLinea.Tienda : l.Estado,
                Costo = l.Costo ?? cosa.Costo,
            });
            if (cosa.ProductoId is { } productoId) RecordarPrecio(negocioId, productoId, cosa.ProveedorId, cosa.Costo, fecha);
        }

        var numeros = llegada.AExistencias.Index().ToDictionary(c => c.Item.Cosa, c => c.Index + 1);
        var lineas = _delViaje.Where(l => l.Key.NegocioId == negocioId).Select(l => l.Value).ToList();
        _viajesCerrados.Add(new(negocioId, viajeId, visto, fecha, lineas.ToDictionary(
            l => l.Cosa, l => new LineaCerrada(l, numeros.TryGetValue(l.Cosa, out var numero) ? numero : null,
                numeros.ContainsKey(l.Cosa)
                || LineaDe(negocioId, l.Cosa) is { Estado: EstadoDeLinea.Cancelado, EntradaNumero: not null })), porLlegar.Cosas));
        _viajesAbiertos[negocioId] = Guid.NewGuid();
        foreach (var linea in lineas)
        {
            var deEncargo = LineaDe(negocioId, linea.Cosa)?.Estado;
            if (linea.ParaElSiguiente(deEncargo, TieneHabitual(negocioId, linea.Cosa)) is { } siguiente)
                _delViaje[(negocioId, linea.Cosa)] = siguiente;
            else
                _delViaje.Remove((negocioId, linea.Cosa));
        }
        return ResultadoDeLlegada.Hecho;
    }

    public Task<IReadOnlyList<SinCosto>> SinCosto(Guid negocioId)
    {
        lock (_candado)
        {
            var deEntradas = _entradas.Where(e => e.NegocioId == negocioId).SelectMany(e => e.Lineas.Index()
                .Where(l => l.Item.Costo is null)
                .Select(l => new SinCosto(e.Id, l.Index + 1, null, null, _productos[(negocioId, l.Item.ProductoId)].Nombre,
                    l.Item.Cantidad, l.Item.ProveedorId, e.Fecha)));
            var apartadas = ApartadoEnViajes(negocioId)
                .Where(a => a.Linea.Costo is null)
                .Select(a => new SinCosto(null, null, a.Cosa.EncargoId, a.Cosa.LineaId, a.Linea.Descripcion, a.Linea.Cantidad,
                    a.Marca.ProveedorId, a.Viaje.LlegoEl))
                .DistinctBy(l => (l.EncargoId, l.LineaId));
            return Task.FromResult<IReadOnlyList<SinCosto>>([.. deEntradas.Concat(apartadas).OrderBy(l => l.Fecha)]);
        }
    }

    /// <summary>Lo apartado que vino en un Viaje cerrado y no entró a Existencias, del más nuevo al más viejo.</summary>
    private IEnumerable<(ViajeCerrado Viaje, Cosa Cosa, Marca Marca, LineaDeEncargo Linea)> ApartadoEnViajes(Guid negocioId) =>
        from viaje in Enumerable.Reverse(_viajesCerrados)
        where viaje.NegocioId == negocioId
        from cerrada in viaje.Lineas.Values
        where cerrada.Linea.Comprada && cerrada.EntradaNumero is null
        let linea = LineaDe(negocioId, cerrada.Linea.Cosa)
        where linea is not null && linea.Estado.YaLlego() && linea.EntradaNumero is null
        select (viaje, cerrada.Linea.Cosa, cerrada.Linea.Marca, linea);

    public Task<ResultadoDeCosto> CompletarCostoDeEntrada(Guid negocioId, Guid entradaId, int numero, decimal costo)
    {
        lock (_candado) return Task.FromResult(CompletarDeEntrada(negocioId, entradaId, numero, costo));
    }

    private ResultadoDeCosto CompletarDeEntrada(Guid negocioId, Guid entradaId, int numero, decimal costo)
    {
        var donde = _entradas.FindIndex(e => e.NegocioId == negocioId && e.Id == entradaId);
        if (donde < 0 || numero < 1 || numero > _entradas[donde].Lineas.Count) return ResultadoDeCosto.NoExiste;
        var entrada = _entradas[donde];
        var linea = entrada.Lineas[numero - 1];
        if (linea.Costo is { } guardado) return guardado == costo ? ResultadoDeCosto.Hecho : ResultadoDeCosto.YaTiene;

        _entradas[donde] = entrada with
        {
            Lineas = [.. entrada.Lineas.Index().Select(l => l.Index == numero - 1 ? linea with { Costo = costo } : l.Item)],
        };
        if (_viajesCerrados.Find(v => v.NegocioId == negocioId && v.Id == entradaId) is { } viaje)
            PonerPrecio(viaje, viaje.Lineas.Single(l => l.Value.EntradaNumero == numero).Key, costo);
        var llave = (negocioId, linea.ProductoId);
        if (CompletarCostoDeCancelado(negocioId, entradaId, numero, linea.ProductoId, costo))
            _existencias[llave] = _existencias[llave].Completar(linea.Cantidad, costo);
        RecordarPrecio(negocioId, linea.ProductoId, linea.ProveedorId, costo, entrada.Fecha);
        return ResultadoDeCosto.Hecho;
    }

    public Task<ResultadoDeCosto> CompletarCostoDeEncargo(Guid negocioId, Guid encargoId, Guid lineaId, decimal costo)
    {
        lock (_candado)
        {
            var cosa = Cosa.DeEncargo(encargoId, lineaId);
            var (viaje, _, marca, linea) = ApartadoEnViajes(negocioId).FirstOrDefault(a => a.Cosa == cosa);
            if (viaje is null) return Task.FromResult(ResultadoDeCosto.NoExiste);
            if (linea.Costo is { } guardado)
                return Task.FromResult(guardado == costo ? ResultadoDeCosto.Hecho : ResultadoDeCosto.YaTiene);

            CambiarLinea(negocioId, encargoId, lineaId, l => l with { Costo = costo });
            PonerPrecio(viaje, cosa, costo);
            if (linea.ProductoId is { } productoId)
                RecordarPrecio(negocioId, productoId, marca.ProveedorId, costo, viaje.LlegoEl);
            return Task.FromResult(ResultadoDeCosto.Hecho);
        }
    }

    private static void PonerPrecio(ViajeCerrado viaje, Cosa cosa, decimal costo)
    {
        var cerrada = viaje.Lineas[cosa];
        viaje.Lineas[cosa] = cerrada with
        {
            Linea = cerrada.Linea with { Marca = cerrada.Linea.Marca! with { Precio = costo } },
        };
    }
}
