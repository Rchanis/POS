using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Ventas;

public sealed record PedidoFacturada(string? NumeroFel);

public sealed record VentaParaFacturar(Guid Id, string Numero, DateTimeOffset FechaHora, decimal Total, decimal? Gravable, decimal? Iva, Receptor Receptor);

/// <summary>Pequeño Contribuyente: lo que va en la Factura diaria del día (Ventas menores de Q50 a Consumidor Final).</summary>
public sealed record FacturaDiariaPendiente(decimal Total, int Cantidad);

public sealed record DiaParaFacturar(
    DateOnly Fecha, int DiasPendiente, bool Vencido, List<VentaParaFacturar> Ventas, decimal Total, decimal Gravable, decimal Iva,
    FacturaDiariaPendiente? FacturaDiaria);

public sealed record PendienteDeFel(Guid Id, Guid VentaId, string VentaNumero, string Tipo, string? NumeroFel, DateTimeOffset Fecha);

public sealed record ParaFacturar(int PlazoDias, List<DiaParaFacturar> Dias, List<PendienteDeFel> PendientesFel);

/// <summary>
/// Tickets 39 y 40: "Para facturar". En el MVP la FEL se emite fuera del POS; aquí el Dueño ve qué le falta y lo marca.
/// </summary>
public static class RutasParaFacturar
{
    public const string Facturada = "facturada";
    public const string TipoVenta = "venta";
    public const string TipoFacturaDiaria = "facturaDiaria";

    /// <summary>Pequeño Contribuyente: debajo de esto, a Consumidor Final, la Venta entra en la Factura diaria.</summary>
    public const decimal TopeFacturaDiaria = 50m;

    private static readonly TimeSpan Guatemala = TimeSpan.FromHours(-6);

    public static DateOnly DiaEnGuatemala(DateTimeOffset momento) => DateOnly.FromDateTime(momento.ToOffset(Guatemala).DateTime);

    private static bool VaEnFacturaDiaria(Venta v) =>
        v.Regimen == Regimen.PequenoContribuyente && v.Total < TopeFacturaDiaria && v.Receptor.Tipo == "CF";

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var grupo = rutas.GrupoDelNegocio().MapGroup("/para-facturar").SoloDueno();

        grupo.MapGet("", async (Guid negocioId, IRepositorios repos, TimeProvider reloj) =>
        {
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            var plazo = negocio.Configuracion.DiasPlazoFel;
            var hoy = DiaEnGuatemala(reloj.GetUtcNow());
            var ventas = await repos.Ventas.Todos(negocioId);
            var dias = ventas
                .Where(v => v.Estado != "anulada" && v.Fel.Estado != Facturada)
                .GroupBy(v => DiaEnGuatemala(v.FechaHora))
                .OrderByDescending(g => g.Key)
                .Select(g =>
                {
                    var diaria = g.Where(VaEnFacturaDiaria).ToList();
                    var aparte = g.Where(v => !VaEnFacturaDiaria(v)).OrderBy(v => v.FechaHora).ToList();
                    var dias = hoy.DayNumber - g.Key.DayNumber;
                    return new DiaParaFacturar(g.Key, dias, dias > plazo,
                        aparte.Select(v => new VentaParaFacturar(v.Id, v.Numero, v.FechaHora, v.Total, v.Gravable, v.Iva, v.Receptor)).ToList(),
                        g.Sum(v => v.Total), g.Sum(v => v.Gravable ?? 0), g.Sum(v => v.Iva ?? 0),
                        diaria.Count == 0 ? null : new FacturaDiariaPendiente(diaria.Sum(v => v.Total), diaria.Count));
                })
                .ToList();
            var pendientes = ventas
                .SelectMany(v => v.PendientesFel.Where(p => p.HechoEn is null)
                    .Select(p => new PendienteDeFel(p.Id, v.Id, v.Numero, p.Tipo, v.Fel.Numero, p.Fecha)))
                .OrderBy(p => p.Fecha)
                .ToList();
            return Results.Ok(new ParaFacturar(plazo, dias, pendientes));
        });

        grupo.MapPost("/ventas/{ventaId:guid}/facturada", async (Guid negocioId, Guid ventaId, PedidoFacturada pedido, IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Ventas.Obtener(negocioId, ventaId) is not { } venta) return Errores.NoEncontrado("la Venta");
            await repos.Ventas.Guardar(negocioId, Marcar(venta, TipoVenta, pedido.NumeroFel, reloj.GetUtcNow()));
            return Results.NoContent();
        });

        grupo.MapPost("/diaria/{fecha}/facturada", async (Guid negocioId, DateOnly fecha, PedidoFacturada pedido, IRepositorios repos, TimeProvider reloj) =>
        {
            var ahora = reloj.GetUtcNow();
            var delDia = (await repos.Ventas.Todos(negocioId))
                .Where(v => v.Estado != "anulada" && v.Fel.Estado != Facturada && VaEnFacturaDiaria(v) && DiaEnGuatemala(v.FechaHora) == fecha)
                .ToList();
            if (delDia.Count == 0) return Errores.NoEncontrado("la Factura diaria");
            foreach (var venta in delDia) await repos.Ventas.Guardar(negocioId, Marcar(venta, TipoFacturaDiaria, pedido.NumeroFel, ahora));
            return Results.NoContent();
        });

        grupo.MapPost("/pendientes/{pendienteId:guid}/hecho", async (Guid negocioId, Guid pendienteId, IRepositorios repos, TimeProvider reloj) =>
        {
            var venta = (await repos.Ventas.Todos(negocioId)).FirstOrDefault(v => v.PendientesFel.Any(p => p.Id == pendienteId));
            if (venta is null) return Errores.NoEncontrado("el pendiente");
            var ahora = reloj.GetUtcNow();
            await repos.Ventas.Guardar(negocioId, venta with
            {
                PendientesFel = venta.PendientesFel.Select(p => p.Id == pendienteId && p.HechoEn is null ? p with { HechoEn = ahora } : p).ToList(),
            });
            return Results.NoContent();
        });
    }

    private static Venta Marcar(Venta venta, string tipo, string? numero, DateTimeOffset ahora) => venta with
    {
        Fel = venta.Fel with
        {
            Estado = Facturada, Tipo = tipo, Numero = string.IsNullOrWhiteSpace(numero) ? null : numero.Trim(), FacturadaEn = ahora,
        },
    };

    /// <summary>
    /// Al anular o devolver una Venta facturada: qué queda pendiente en el facturador. Null si la Venta no estaba facturada.
    /// </summary>
    public static string? PendienteAl(Venta venta, bool anular) => venta.Fel.Estado != Facturada
        ? null
        : venta.Fel.Tipo == TipoFacturaDiaria ? "corregirFacturaDiaria" : anular ? "anularFel" : "notaCredito";
}
