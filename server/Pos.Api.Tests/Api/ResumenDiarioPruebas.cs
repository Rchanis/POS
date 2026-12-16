using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Pos.Api.Notificaciones;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 44: el Resumen diario por notificación, el único push del MVP.</summary>
public class ResumenDiarioPruebas
{
    private static Task Revisar(ApiDePrueba api) => api.Services.GetRequiredService<EnvioDeResumenDiario>().Revisar();

    private static async Task<(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno)> ConUnDia(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-15T20:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var lija = await api.CrearProducto(dueno, negocio.Sembrado, "Lija", "pza", 5m);
        await dueno.PutAsJsonAsync($"{n}/productos/{lija.Id}/minimo", new { minimo = 10m });
        var (cerrado, abierto, anulada) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await caja.Subir(negocio,
            Operaciones.AperturaTurno(cerrado, 0m, "2026-12-15T07:00:00-06:00"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", cerrado, 100m, "2026-12-15T09:00:00-06:00"),
            OperacionesDeTurno.Corte(cerrado, 100m, 95m, 0m, fechaHora: "2026-12-15T12:00:00-06:00"),
            Operaciones.AperturaTurno(abierto, 0m, "2026-12-15T12:30:00-06:00"),
            Operaciones.Venta(anulada, "C1-0002", abierto, 40m, "2026-12-15T13:00:00-06:00"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", abierto, 60m, "2026-12-15T14:00:00-06:00"));
        await dueno.PostAsJsonAsync($"{n}/ventas/{anulada}/anular", new { motivo = "Error", autorizadoPor = negocio.Sembrado.DuenoId });
        await dueno.PostAsJsonAsync($"{n}/notificaciones/registro", new { token = "token-celular-rosa", plataforma = "android" });
        return (api, negocio, dueno);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_resumen_del_dia_lleva_netas_ventas_ganancia_cortes_anulaciones_existencias_bajas_y_turnos_abiertos(string @base)
    {
        var (api, negocio, dueno) = await ConUnDia(@base);
        await using var _ = api;

        var resumen = await dueno.GetFromJsonAsync<ResumenDiario>($"/negocios/{negocio.NegocioId}/resumen-diario?fecha=2026-12-15");

        Assert.Equal((160m, 2, -5m, 1, 1, 0, 1), (resumen!.VentasNetas, resumen.NumeroDeVentas, resumen.DiferenciaDeCortes,
            resumen.Anulaciones, resumen.ExistenciasBajas, resumen.Devoluciones, resumen.TurnosAbiertos));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Llega_a_las_21_de_guatemala_a_los_dispositivos_del_dueno_una_sola_vez(string @base)
    {
        var (api, _, _) = await ConUnDia(@base);
        await using var _a = api;

        await Revisar(api);
        var antes = api.Notificaciones.Enviadas.Count;
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-16T03:00:00Z")); // 9:00 p. m. del 15 en Guatemala
        await Revisar(api);
        await Revisar(api);

        Assert.Equal(0, antes);
        var (token, titulo, texto) = api.Notificaciones.Enviadas.Single();
        Assert.Equal("token-celular-rosa", token);
        Assert.Contains("Resumen", titulo);
        Assert.Contains("Q160.00", texto);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_hora_se_cambia_y_se_puede_apagar(string @base)
    {
        var (api, negocio, dueno) = await ConUnDia(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var cambio = await dueno.PutAsJsonAsync($"{n}/resumen-diario/ajustes", new { encendido = true, hora = "19:30" });
        await Revisar(api);
        var aLas1930 = api.Notificaciones.Enviadas.Count;
        await dueno.PutAsJsonAsync($"{n}/resumen-diario/ajustes", new { encendido = false, hora = "19:30" });
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-16T20:00:00-06:00"));
        await Revisar(api);

        Assert.Equal(HttpStatusCode.NoContent, cambio.StatusCode);
        Assert.Equal(1, aLas1930);
        Assert.Equal(1, api.Notificaciones.Enviadas.Count);
        var ajustes = await dueno.GetFromJsonAsync<AjustesDeResumen>($"{n}/resumen-diario/ajustes");
        Assert.Equal((false, "19:30"), (ajustes!.Encendido, ajustes.Hora));
    }
}

public sealed record ResumenDiario(
    decimal VentasNetas, int NumeroDeVentas, decimal Ganancia, decimal DiferenciaDeCortes, int Anulaciones, int Devoluciones,
    int ExistenciasBajas, int TurnosAbiertos);

public sealed record AjustesDeResumen(bool Encendido, string Hora);
