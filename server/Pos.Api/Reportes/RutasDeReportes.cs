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
    }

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
