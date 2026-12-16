using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 43: reportes de Cortes de caja, Anulaciones y Devoluciones, y Ventas sin comprobante.</summary>
public class ReportesDeCajaPruebas
{
    private const string Dia = "desde=2026-12-15&hasta=2026-12-15";

    private static async Task<(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Luis)> Armar(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-15T12:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var luis = (await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios", new { nombre = "Luis", pin = "4821" }))
            .Content.ReadFromJsonAsync<UsuarioListado>())!.Id;
        return (api, negocio, dueno, caja, luis);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Cortes_con_esperado_contado_diferencia_y_nota_y_faltantes_y_sobrantes_por_cajero(string @base)
    {
        var (api, negocio, dueno, caja, luis) = await Armar(@base);
        await using var _ = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var (manana, tarde, otroDia) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await caja.Subir(negocio,
            Operaciones.AperturaTurno(manana, 0m, "2026-12-15T07:00:00-06:00"),
            OperacionesDeTurno.Corte(manana, 500m, 490m, 0m, usuarioId: luis, fechaHora: "2026-12-15T12:00:00-06:00"),
            Operaciones.AperturaTurno(tarde, 0m, "2026-12-15T12:30:00-06:00"),
            OperacionesDeTurno.Corte(tarde, 300m, 305m, 0m, usuarioId: luis, fechaHora: "2026-12-15T19:00:00-06:00"),
            Operaciones.AperturaTurno(otroDia, 0m, "2026-12-16T07:00:00-06:00"),
            OperacionesDeTurno.Corte(otroDia, 100m, 100m, 0m, usuarioId: luis, fechaHora: "2026-12-16T19:00:00-06:00"));
        await dueno.PostAsJsonAsync($"{n}/turnos/{manana}/notas", new { nota = "Faltaron Q10, se repone mañana" });

        var reporte = await dueno.GetFromJsonAsync<ReporteDeCortes>($"{n}/reportes/cortes?{Dia}");

        Assert.Equal([(500m, 490m, -10m), (300m, 305m, 5m)], reporte!.Cortes.Select(c => (c.Esperado, c.Contado, c.Diferencia)));
        Assert.Equal(["Faltaron Q10, se repone mañana"], reporte.Cortes[0].Notas);
        Assert.Equal(("Luis", 10m, 5m), (reporte.PorCajero.Single().Nombre, reporte.PorCajero[0].Faltantes, reporte.PorCajero[0].Sobrantes));
        Assert.Contains("Faltaron Q10", await ReportesPruebas.TextoDeLaHoja(await dueno.GetAsync($"{n}/reportes/cortes?{Dia}&formato=xlsx")));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Anulaciones_y_devoluciones_con_quien_pidio_y_quien_autorizo(string @base)
    {
        var (api, negocio, dueno, caja, _) = await Armar(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var turno = Guid.NewGuid();
        var (anulada, devuelta) = (Guid.NewGuid(), Guid.NewGuid());
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(anulada, "C1-0001", turno, 40m),
            Operaciones.Venta(devuelta, "C1-0002", turno, 60m, cantidad: 2, precio: 30m));
        var luis = await api.SesionDeCajero(negocio, "Ana", "5555");
        var duenoId = negocio.Sembrado.DuenoId;
        await luis.PostAsJsonAsync($"{n}/ventas/{anulada}/anular", new { motivo = "Cobró de más", autorizadoPor = duenoId });
        await luis.PostAsJsonAsync($"{n}/ventas/{devuelta}/devoluciones", new
        {
            turnoId = turno, metodo = "Efectivo", autorizadoPor = duenoId, lineas = new[] { new { indice = 0, cantidad = 1m, destino = "existencias" } },
        });

        var lista = await dueno.GetFromJsonAsync<List<AnulacionODevolucion>>($"{n}/reportes/anulaciones-devoluciones?{Dia}");

        Assert.Equal(
            [("anulacion", "C1-0001", 40m, "Ana", "Don Beto", "Cobró de más"), ("devolucion", "C1-0002", 30m, "Ana", "Don Beto", (string?)null)],
            lista!.Select(x => (x.Tipo, x.VentaNumero, x.Monto, x.PedidoPor, x.AutorizadoPor, x.Motivo)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Las_ventas_se_filtran_por_las_que_no_tienen_comprobante(string @base)
    {
        var (api, negocio, dueno, caja, _) = await Armar(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 40m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", turno, 60m, marcas: ["comprobante pendiente"]));

        var sinComprobante = await dueno.GetFromJsonAsync<List<VentaListada>>($"{n}/ventas?sinComprobante=true");
        var delDia = await dueno.GetFromJsonAsync<List<VentaListada>>($"{n}/ventas?{Dia}");

        Assert.Equal(["C1-0002"], sinComprobante!.Select(v => v.Numero));
        Assert.Equal(2, delDia!.Count);
    }
}

public sealed record CorteEnReporte(Guid TurnoId, decimal Esperado, decimal Contado, decimal Diferencia, List<string> Notas);

public sealed record FaltantesDeCajero(string Nombre, decimal Faltantes, decimal Sobrantes);

public sealed record ReporteDeCortes(List<CorteEnReporte> Cortes, List<FaltantesDeCajero> PorCajero);

public sealed record AnulacionODevolucion(string Tipo, string VentaNumero, decimal Monto, string PedidoPor, string AutorizadoPor, string? Motivo);

public sealed record VentaListada(string Numero);
