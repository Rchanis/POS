using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;
using Pos.Api.Ventas;

namespace Pos.Api.Reportes;

public sealed record TotalPorMetodo(string Metodo, decimal Total);

public sealed record CajaSinSincronizar(Guid CajaId, string Caja, DateTimeOffset? UltimaSincronizacion, int Pendientes);

public sealed record ResumenDeVentas(
    DateOnly Desde, DateOnly Hasta, decimal Ventas, decimal Devoluciones, decimal VentasNetas, int NumeroDeVentas,
    List<TotalPorMetodo> PorMetodo, decimal CobradoDeFiados, List<CajaSinSincronizar> SinSincronizar);

public sealed record ProductoVendido(
    Guid? ProductoId, string Nombre, decimal Monto, decimal? Ganancia, decimal CantidadBase, string UnidadBase,
    decimal? CantidadAlmacen, string? UnidadAlmacen);

public sealed record LineaSinCosto(Guid VentaId, string VentaNumero, DateTimeOffset FechaHora, string Descripcion, decimal Total);

/// <summary>Ganancia = lo vendido con Costo − su Costo guardado − lo que se perdió en Devoluciones del periodo.</summary>
public sealed record ReporteGanancia(
    DateOnly Desde, DateOnly Hasta, decimal VentasConCosto, decimal Costo, decimal GananciaDevuelta, decimal Ganancia, decimal? Margen,
    decimal MontoSinCosto, List<LineaSinCosto> SinCosto);

/// <summary>El periodo (días de Guatemala, ambos incluidos) y los filtros de Caja y Cajero de un reporte.</summary>
public sealed record FiltroDeReporte(DateOnly Desde, DateOnly Hasta, Guid? CajaId, Guid? UsuarioId)
{
    public bool Incluye(DateTimeOffset momento)
    {
        var dia = RutasParaFacturar.DiaEnGuatemala(momento);
        return dia >= Desde && dia <= Hasta;
    }

    /// <summary>Una Venta cuenta en su fecha y hora; la anulada no cuenta.</summary>
    public IEnumerable<Venta> Ventas(IEnumerable<Venta> ventas) => ventas.Where(v =>
        v.Estado != "anulada" && Incluye(v.FechaHora) && (CajaId is null || v.CajaId == CajaId) && (UsuarioId is null || v.UsuarioId == UsuarioId));

    public string Nombre(string reporte) => $"{reporte} {Desde:yyyy-MM-dd} a {Hasta:yyyy-MM-dd}";
}

/// <summary>Tickets 41 y 42: Reportes del Dueño. Cada uno en JSON, o en Excel con formato=xlsx.</summary>
public static class RutasDeReportes
{
    /// <summary>Una Caja con Turno abierto que lleva más que esto sin bajar seguramente está sin conexión.</summary>
    public static readonly TimeSpan SinSincronizarDespues = TimeSpan.FromMinutes(10);

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var reportes = rutas.GrupoDelNegocio().MapGroup("/reportes").SoloDueno();

        reportes.MapGet("/resumen", async (Guid negocioId, DateOnly? desde, DateOnly? hasta, Guid? cajaId, Guid? usuarioId, string? formato,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (desde is null || hasta is null) return Errores.FaltanCampos(["desde", "hasta"]);
            var filtro = new FiltroDeReporte(desde.Value, hasta.Value, cajaId, usuarioId);
            var resumen = await Resumen(repos, negocioId, filtro, reloj.GetUtcNow());
            return formato == "xlsx" ? Excel.Archivo(filtro.Nombre("Resumen de ventas"), HojaDeResumen(resumen)) : Results.Ok(resumen);
        });

        reportes.MapGet("/mas-vendidos", async (Guid negocioId, DateOnly? desde, DateOnly? hasta, Guid? cajaId, Guid? usuarioId, string? orden,
            string? formato, IRepositorios repos) =>
        {
            if (desde is null || hasta is null) return Errores.FaltanCampos(["desde", "hasta"]);
            var filtro = new FiltroDeReporte(desde.Value, hasta.Value, cajaId, usuarioId);
            var lista = await MasVendidos(repos, negocioId, filtro, orden == "ganancia");
            return formato == "xlsx" ? Excel.Archivo(filtro.Nombre("Más vendidos"), HojaDeMasVendidos(lista)) : Results.Ok(lista);
        });

        reportes.MapGet("/ganancia", async (Guid negocioId, DateOnly? desde, DateOnly? hasta, Guid? cajaId, Guid? usuarioId, string? formato,
            IRepositorios repos) =>
        {
            if (desde is null || hasta is null) return Errores.FaltanCampos(["desde", "hasta"]);
            var filtro = new FiltroDeReporte(desde.Value, hasta.Value, cajaId, usuarioId);
            var ganancia = await Ganancia(repos, negocioId, filtro);
            return formato == "xlsx" ? Excel.Archivo(filtro.Nombre("Ganancia"), HojaDeGanancia(ganancia)) : Results.Ok(ganancia);
        });
    }

    /// <summary>El Costo guardado de la línea: Costo por la Unidad vendida × Cantidad. Null si la línea no tenía Costo.</summary>
    private static decimal? CostoDe(LineaVenta l) => l.Costo is { } c ? Math.Round(c * l.Cantidad, 2, MidpointRounding.AwayFromZero) : null;

    /// <summary>
    /// Productos más vendidos, por monto o por Ganancia. Las Presentaciones suman a su Producto en Unidad base; la Cantidad
    /// también va en Unidad de almacén si el Producto la tiene.
    /// </summary>
    public static async Task<List<ProductoVendido>> MasVendidos(IRepositorios repos, Guid negocioId, FiltroDeReporte filtro, bool porGanancia)
    {
        var productos = (await repos.Productos.Todos(negocioId)).ToDictionary(p => p.Id);
        var lista = filtro.Ventas(await repos.Ventas.Todos(negocioId))
            .SelectMany(v => v.Lineas)
            .GroupBy(l => l.ProductoId is { } id && productos.ContainsKey(id) ? id.ToString() : l.Descripcion)
            .Select(g =>
            {
                var primera = g.First();
                var producto = primera.ProductoId is { } id ? productos.GetValueOrDefault(id) : null;
                var cantidadBase = g.Sum(l => producto is null ? l.Cantidad : l.Cantidad * Existencias.EquivalenciaDeLinea(producto, l));
                var conCosto = g.Where(l => l.Costo is not null).ToList();
                var almacen = producto?.UnidadAlmacen;
                return new ProductoVendido(
                    producto?.Id, producto?.Nombre ?? primera.Descripcion, g.Sum(l => l.Total),
                    conCosto.Count == 0 ? null : conCosto.Sum(l => l.Total - CostoDe(l)!.Value),
                    cantidadBase, producto?.UnidadBase.Codigo ?? primera.Unidad,
                    almacen is { Equivalencia: > 0 } ? Math.Round(cantidadBase / almacen.Equivalencia, 3) : null, almacen?.Plural);
            });
        return (porGanancia
                ? lista.OrderByDescending(p => p.Ganancia.HasValue).ThenByDescending(p => p.Ganancia).ThenByDescending(p => p.Monto)
                : lista.OrderByDescending(p => p.Monto))
            .ToList();
    }

    public static async Task<ReporteGanancia> Ganancia(IRepositorios repos, Guid negocioId, FiltroDeReporte filtro)
    {
        var todas = await repos.Ventas.Todos(negocioId);
        var ventas = filtro.Ventas(todas).ToList();
        var lineas = ventas.SelectMany(v => v.Lineas.Select(l => (Venta: v, Linea: l))).ToList();
        var conCosto = lineas.Where(x => x.Linea.Costo is not null).ToList();
        var sinCosto = lineas.Where(x => x.Linea.Costo is null)
            .Select(x => new LineaSinCosto(x.Venta.Id, x.Venta.Numero, x.Venta.FechaHora, x.Linea.Descripcion, x.Linea.Total))
            .ToList();
        var vendido = conCosto.Sum(x => x.Linea.Total);
        var costo = conCosto.Sum(x => CostoDe(x.Linea)!.Value);
        // Lo devuelto en el periodo deja de ser Ganancia: su monto menos su Costo guardado proporcional.
        var devuelta = todas
            .Where(v => v.Estado != "anulada" && (filtro.CajaId is null || v.CajaId == filtro.CajaId))
            .SelectMany(v => v.Devoluciones
                .Where(d => filtro.Incluye(d.Fecha) && (filtro.UsuarioId is null || d.PedidoPor == filtro.UsuarioId))
                .SelectMany(d => d.Lineas.Select(l => (Linea: v.Lineas[l.Indice], Devuelta: l))))
            .Where(x => x.Linea.Costo is not null)
            .Sum(x => x.Devuelta.Monto - Math.Round(x.Linea.Costo!.Value * x.Devuelta.Cantidad, 2, MidpointRounding.AwayFromZero));
        var ganancia = vendido - costo - devuelta;
        return new ReporteGanancia(filtro.Desde, filtro.Hasta, vendido, costo, devuelta, ganancia,
            vendido == 0 ? null : Math.Round(ganancia / vendido * 100, 1), sinCosto.Sum(l => l.Total), sinCosto);
    }

    private static HojaExcel HojaDeMasVendidos(List<ProductoVendido> lista) => new("Más vendidos",
    [
        ["Producto", "Monto", "Ganancia", "Cantidad", "Unidad", "Cantidad en almacén", "Unidad de almacén"],
        .. lista.Select(p => (IReadOnlyList<object?>)[p.Nombre, p.Monto, p.Ganancia, p.CantidadBase, p.UnidadBase, p.CantidadAlmacen, p.UnidadAlmacen]),
    ]);

    private static HojaExcel HojaDeGanancia(ReporteGanancia g) => new("Ganancia",
    [
        ["Ganancia", $"{g.Desde:yyyy-MM-dd} a {g.Hasta:yyyy-MM-dd}"],
        [],
        ["Ventas con Costo", g.VentasConCosto],
        ["Costo", g.Costo],
        ["Devoluciones", g.GananciaDevuelta],
        ["Ganancia", g.Ganancia],
        ["Margen %", g.Margen],
        [],
        ["Sin Costo", g.MontoSinCosto],
        ["Venta", "Fecha", "Descripción", "Total"],
        .. g.SinCosto.Select(l => (IReadOnlyList<object?>)[l.VentaNumero, l.FechaHora, l.Descripcion, l.Total]),
    ]);

    public static async Task<ResumenDeVentas> Resumen(IRepositorios repos, Guid negocioId, FiltroDeReporte filtro, DateTimeOffset ahora)
    {
        var ventas = filtro.Ventas(await repos.Ventas.Todos(negocioId)).ToList();
        var turnos = await repos.Turnos.Todos(negocioId);
        var cajaDeTurno = turnos.ToDictionary(t => t.Id, t => t.CajaId);
        bool DeLaCaja(Guid turnoId) => filtro.CajaId is null || cajaDeTurno.GetValueOrDefault(turnoId) == filtro.CajaId;

        // La Devolución resta en su propia fecha, en la Caja del Turno de donde salió el dinero.
        var devoluciones = turnos.SelectMany(t => t.Devoluciones)
            .Where(d => filtro.Incluye(d.Fecha) && DeLaCaja(d.TurnoId) && (filtro.UsuarioId is null || d.PedidoPor == filtro.UsuarioId))
            .Sum(d => d.Monto);
        var abonos = turnos.SelectMany(t => t.Abonos)
            .Where(a => a.Metodo != Configuracion.Fiado && filtro.Incluye(a.FechaHora) && DeLaCaja(a.TurnoId)
                && (filtro.UsuarioId is null || a.UsuarioId == filtro.UsuarioId))
            .Sum(a => a.Monto);
        // El efectivo cuenta lo que se quedó: lo recibido menos el vuelto.
        var porMetodo = ventas
            .SelectMany(v => v.Pagos.Select(p => (p.Metodo, Monto: p.Metodo == Configuracion.Efectivo ? p.Monto - v.Vuelto : p.Monto)))
            .GroupBy(p => p.Metodo)
            .Select(g => new TotalPorMetodo(g.Key, g.Sum(p => p.Monto)))
            .OrderByDescending(m => m.Total)
            .ToList();
        var total = ventas.Sum(v => v.Total);
        return new ResumenDeVentas(filtro.Desde, filtro.Hasta, total, devoluciones, total - devoluciones, ventas.Count, porMetodo, abonos,
            await SinSincronizar(repos, negocioId, turnos, ahora));
    }

    /// <summary>Cajas con Ventas o cortes sin subir: lo que reportó al bajar, o un Turno abierto sin bajar hace rato.</summary>
    private static async Task<List<CajaSinSincronizar>> SinSincronizar(IRepositorios repos, Guid negocioId, IReadOnlyList<Turno> turnos, DateTimeOffset ahora)
    {
        var conTurnoAbierto = turnos.Where(t => t.Corte is null).Select(t => t.CajaId).ToHashSet();
        return (await repos.Dispositivos.Todos(negocioId))
            .Where(d => d.Tipo == TipoDispositivo.Caja)
            .Where(d => d.PendientesSinSubir > 0
                || (conTurnoAbierto.Contains(d.Id) && (d.UltimaSincronizacion is null || ahora - d.UltimaSincronizacion > SinSincronizarDespues)))
            .Select(d => new CajaSinSincronizar(d.Id, d.Nombre, d.UltimaSincronizacion, d.PendientesSinSubir))
            .ToList();
    }

    private static HojaExcel HojaDeResumen(ResumenDeVentas r) => new("Resumen de ventas",
    [
        ["Resumen de ventas", $"{r.Desde:yyyy-MM-dd} a {r.Hasta:yyyy-MM-dd}"],
        [],
        ["Ventas", r.Ventas],
        ["Devoluciones", r.Devoluciones],
        ["Ventas netas", r.VentasNetas],
        ["Número de Ventas", r.NumeroDeVentas],
        [],
        ["Por método", "Total"],
        .. r.PorMetodo.Select(m => (IReadOnlyList<object?>)[m.Metodo, m.Total]),
        [],
        ["Cobrado de Fiados", r.CobradoDeFiados],
    ]);
}
