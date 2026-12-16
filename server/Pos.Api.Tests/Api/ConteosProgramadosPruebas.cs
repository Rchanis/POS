using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 35: Conteos programados que aparecen como tarjeta en la Caja y quedan "atrasados" sin acumularse.</summary>
public class ConteosProgramadosPruebas
{
    private static readonly DateTimeOffset Lunes = new(2026, 12, 14, 8, 0, 0, TimeSpan.FromHours(-6));

    private static async Task<(ApiDePrueba, NegocioConCaja, HttpClient)> ConTubo(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(Lunes);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo PVC", unidadBase = "m", precio = 12m });
        return (api, negocio, dueno);
    }

    private static Task<List<ConteoPendiente>?> Pendientes(HttpClient quien, NegocioConCaja negocio) =>
        quien.GetFromJsonAsync<List<ConteoPendiente>>($"/negocios/{negocio.NegocioId}/conteos/pendientes");

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_conteo_semanal_aparece_el_dia_que_toca_y_queda_atrasado_sin_acumularse(string @base)
    {
        var (api, negocio, dueno) = await ConTubo(@base);
        await using var _ = api;
        var n = $"/negocios/{negocio.NegocioId}";
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        var programar = await dueno.PostAsJsonAsync($"{n}/conteos/programaciones",
            new { frecuencia = "semanal", desde = "2026-12-16", seleccion = new { todos = true } });
        var antes = await Pendientes(luis, negocio);
        api.Reloj.Fijar(Lunes.AddDays(2));
        var elDia = await Pendientes(luis, negocio);
        api.Reloj.Fijar(Lunes.AddDays(17));
        var tresSemanasDespues = await Pendientes(luis, negocio);

        Assert.Equal(HttpStatusCode.OK, programar.StatusCode);
        Assert.Empty(antes!);
        Assert.False(Assert.Single(elDia!).Atrasado);
        Assert.True(Assert.Single(tresSemanasDespues!).Atrasado);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Empezarlo_crea_el_conteo_y_la_tarjeta_vuelve_en_el_siguiente_periodo(string @base)
    {
        var (api, negocio, dueno) = await ConTubo(@base);
        await using var _ = api;
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PostAsJsonAsync($"{n}/conteos/programaciones", new { frecuencia = "semanal", desde = "2026-12-01", seleccion = new { todos = true } });
        var pendiente = (await Pendientes(dueno, negocio))!.Single();

        var conteo = await (await dueno.PostAsync($"{n}/conteos/programaciones/{pendiente.ProgramacionId}/empezar", null))
            .Content.ReadFromJsonAsync<ConteoVista>();
        var despues = await Pendientes(dueno, negocio);
        // Sigue el día de la semana programado: 1, 8, 15… de diciembre.
        api.Reloj.Fijar(Lunes.AddDays(1));
        var laOtraSemana = await Pendientes(dueno, negocio);

        Assert.Equal(["Tubo PVC"], conteo!.Lineas.Select(l => l.Nombre));
        Assert.Empty(despues!);
        Assert.False(Assert.Single(laOtraSemana!).Atrasado);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_conteo_pedido_una_vez_no_vuelve(string @base)
    {
        var (api, negocio, dueno) = await ConTubo(@base);
        await using var _ = api;
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PostAsJsonAsync($"{n}/conteos/programaciones", new { frecuencia = "una", desde = "2026-12-14", seleccion = new { todos = true } });
        var pendiente = (await Pendientes(dueno, negocio))!.Single();

        await dueno.PostAsync($"{n}/conteos/programaciones/{pendiente.ProgramacionId}/empezar", null);
        api.Reloj.Fijar(Lunes.AddDays(60));

        Assert.Empty((await Pendientes(dueno, negocio))!);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_programa(string @base)
    {
        var (api, negocio, _) = await ConTubo(@base);
        await using var _a = api;
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        var respuesta = await luis.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/conteos/programaciones",
            new { frecuencia = "una", desde = "2026-12-14", seleccion = new { todos = true } });

        Assert.Equal(HttpStatusCode.Forbidden, respuesta.StatusCode);
    }
}

public sealed record ConteoPendiente(Guid ProgramacionId, string Frecuencia, DateOnly Vence, bool Atrasado);
