using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Pos.Api.Negocios;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 49: el Negocio pasa por normal, gracia, Solo consulta y borrado según los pagos que marca soporte.</summary>
public class EstadoDePagoPruebas
{
    private static async Task<(NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, HttpClient Soporte)> PagadoHasta15(ApiDePrueba api)
    {
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var soporte = api.CreateClient();
        soporte.DefaultRequestHeaders.Add("X-Clave-Soporte", ApiDePrueba.ClaveDeSoporte);
        await soporte.PostAsJsonAsync($"/soporte/negocios/{negocio.NegocioId}/pagos", new { pagadoHasta = "2026-12-15", monto = 150m });
        return (negocio, dueno, caja, soporte);
    }

    private static void Hoy(ApiDePrueba api, string dia) => api.Reloj.Fijar(DateTimeOffset.Parse($"{dia}T10:00:00-06:00"));

    private static async Task<NegocioConPago> Negocio(HttpClient dueno, NegocioConCaja negocio) =>
        (await dueno.GetFromJsonAsync<NegocioConPago>($"/negocios/{negocio.NegocioId}"))!;

    private static Task<HttpResponseMessage> CrearProducto(HttpClient dueno, NegocioConCaja negocio) =>
        dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", new { nombre = "Lija", unidadBase = "pza", precio = 3m });

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Al_vencer_hay_10_dias_de_gracia_vendiendo_normal_con_aviso(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja, _) = await PagadoHasta15(api);
        Hoy(api, "2026-12-15");
        var alDia = await Negocio(dueno, negocio);
        Hoy(api, "2026-12-20");

        var enGracia = await caja.GetFromJsonAsync<BajadaConPago>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");

        Assert.Equal("Normal", alDia.EstadoDePago);
        Assert.Equal(("Gracia", 5), (enGracia!.Negocio.EstadoDePago, enGracia.Negocio.DiasParaSoloConsulta));
        Assert.Equal(HttpStatusCode.Created, (await CrearProducto(dueno, negocio)).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task En_solo_consulta_no_se_cambia_nada_pero_se_ve_se_exporta_y_las_cajas_terminan_de_subir(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja, _) = await PagadoHasta15(api);
        Hoy(api, "2026-12-26");
        var turno = Guid.NewGuid();

        var crear = await CrearProducto(dueno, negocio);
        var subida = await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m), Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 10m));

        Assert.Equal("SoloConsulta", (await Negocio(dueno, negocio)).EstadoDePago);
        Assert.Equal(HttpStatusCode.PaymentRequired, crear.StatusCode);
        Assert.Equal("solo_consulta", (await crear.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
        Assert.Empty(subida.Rechazadas);
        Assert.Equal(HttpStatusCode.OK, (await dueno.GetAsync($"/negocios/{negocio.NegocioId}/ventas")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await dueno.GetAsync($"/negocios/{negocio.NegocioId}/exportar")).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Pagar_en_solo_consulta_vuelve_a_normal_con_todo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _, soporte) = await PagadoHasta15(api);
        Hoy(api, "2026-12-26");

        await soporte.PostAsJsonAsync($"/soporte/negocios/{negocio.NegocioId}/pagos", new { pagadoHasta = "2027-01-15" });

        Assert.Equal("Normal", (await Negocio(dueno, negocio)).EstadoDePago);
        Assert.Equal(HttpStatusCode.Created, (await CrearProducto(dueno, negocio)).StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Avisa_por_correo_a_los_60_y_85_dias_y_a_los_90_borra_los_datos(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja, _) = await PagadoHasta15(api);
        Hoy(api, "2026-12-15");
        await CrearProducto(dueno, negocio);
        var revision = api.Services.GetRequiredService<RevisionDeEstadoDePago>();
        var correo = negocio.Sembrado.Correo;

        Hoy(api, "2027-02-13"); // 60 días
        await revision.Revisar();
        await revision.Revisar();
        var a60 = api.Correo.Para(correo).Count(c => c.Asunto.Contains("pago"));
        Hoy(api, "2027-03-10"); // 85 días
        await revision.Revisar();
        var a85 = api.Correo.Para(correo).Count(c => c.Asunto.Contains("pago"));
        var productosAntes = (await api.Repositorios.Productos.Todos(negocio.NegocioId)).Count;
        Hoy(api, "2027-03-15"); // 90 días
        await revision.Revisar();

        Assert.Equal((1, 2, 1), (a60, a85, productosAntes));
        Assert.Empty(await api.Repositorios.Productos.Todos(negocio.NegocioId));
        Assert.Equal("Borrado", (await Negocio(dueno, negocio)).EstadoDePago);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Los_dias_son_parametros(string @base)
    {
        await using var api = new ApiDePrueba(@base, ("EstadoDePago:DiasGracia", "3"));
        var (negocio, dueno, _, _) = await PagadoHasta15(api);
        Hoy(api, "2026-12-19");

        Assert.Equal("SoloConsulta", (await Negocio(dueno, negocio)).EstadoDePago);
    }
}

public sealed record NegocioConPago(string EstadoDePago, int? DiasParaSoloConsulta, DateOnly? PagadoHasta);

public sealed record BajadaConPago(NegocioConPago Negocio);
