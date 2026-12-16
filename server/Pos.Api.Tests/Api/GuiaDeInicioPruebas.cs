using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 38: la Guía de inicio del Dueño y Primeros pasos.</summary>
public class GuiaDeInicioPruebas
{
    /// <summary>Un Negocio recién creado por soporte, con su Dueño ya con contraseña y sesión.</summary>
    private static async Task<(Guid NegocioId, HttpClient Duena)> NegocioNuevo(ApiDePrueba api)
    {
        var soporte = api.CreateClient();
        soporte.DefaultRequestHeaders.Add("X-Clave-Soporte", ApiDePrueba.ClaveDeSoporte);
        var creado = (await (await soporte.PostAsJsonAsync("/soporte/negocios",
            new { nombre = "Tienda", duenoNombre = "Rosa", correo = "rosa@tienda.gt", plan = "Básico" })).Content.ReadFromJsonAsync<NegocioCreadoPorSoporte>())!;
        await api.CreateClient().PostAsJsonAsync("/sesiones/restablecer", new { token = api.Correo.UltimoToken("rosa@tienda.gt"), contrasena = "clave-rosa-1" });
        var sesion = (await (await api.CreateClient().PostAsJsonAsync("/sesiones", new { correo = "rosa@tienda.gt", contrasena = "clave-rosa-1" }))
            .Content.ReadFromJsonAsync<SesionDePrueba>())!;
        var duena = api.CreateClient();
        duena.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sesion.Token);
        return (creado.NegocioId, duena);
    }

    private static Task<EstadoDeGuia?> Guia(HttpClient duena, Guid negocioId) =>
        duena.GetFromJsonAsync<EstadoDeGuia>($"/negocios/{negocioId}/guia");

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_guia_pide_en_orden_y_retoma_donde_quedo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);
        var n = $"/negocios/{negocioId}";

        var alEmpezar = await Guia(duena, negocioId);
        await duena.PutAsJsonAsync($"{n}/guia/negocio", new { nombre = "Tienda Doña Rosa", regimen = "PequenoContribuyente" });
        var trasElNombre = await Guia(duena, negocioId);
        await duena.PostAsync($"{n}/guia/aviso-fel", null);
        await duena.PutAsJsonAsync($"{n}/usuarios/yo/pin", new { pin = "1990" });
        var trasElPin = await Guia(duena, negocioId);

        Assert.Equal(["negocio", "avisoFel", "pin", "dispositivo", "primerTurno"], alEmpezar!.Pendientes);
        Assert.Equal(["avisoFel", "pin", "dispositivo", "primerTurno"], trasElNombre!.Pendientes);
        Assert.Equal(["dispositivo", "primerTurno"], trasElPin!.Pendientes);
        var negocio = await duena.GetFromJsonAsync<NegocioDeGuia>(n);
        Assert.Equal(("Tienda Doña Rosa", "PequenoContribuyente"), (negocio!.Nombre, negocio.Regimen));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Con_una_caja_y_su_primer_turno_la_guia_termina_y_la_caja_ya_puede_vender(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);
        var n = $"/negocios/{negocioId}";
        await duena.PutAsJsonAsync($"{n}/guia/negocio", new { nombre = "Tienda", regimen = "General" });
        await duena.PostAsync($"{n}/guia/aviso-fel", null);
        await duena.PutAsJsonAsync($"{n}/usuarios/yo/pin", new { pin = "1990" });
        var dispositivo = (await (await duena.PostAsJsonAsync($"{n}/dispositivos", new { tipo = "Caja" })).Content.ReadFromJsonAsync<DispositivoRespuesta>())!;
        var caja = api.ClienteDeLaCaja(dispositivo);
        var antesDelTurno = await caja.GetFromJsonAsync<BajadaConGuia>($"{n}/caja/bajada?marca=0");
        await caja.Subir(new NegocioConCaja(new NegocioSembrado(negocioId, Guid.Empty, "", ""), dispositivo), Operaciones.AperturaTurno(Guid.NewGuid(), 0m));

        var guia = await Guia(duena, negocioId);

        Assert.False(antesDelTurno!.Negocio.GuiaPendiente);
        Assert.Empty(guia!.Pendientes);
        Assert.Equal(["productos", "nit", "logo", "impresora", "cajeros"], guia.PrimerosPasos.Select(p => p.Paso));
        Assert.All(guia.PrimerosPasos, p => Assert.False(p.Hecho));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Mientras_falte_un_paso_obligatorio_la_caja_no_vende(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);
        var dispositivo = (await (await duena.PostAsJsonAsync($"/negocios/{negocioId}/dispositivos", new { tipo = "Caja" })).Content.ReadFromJsonAsync<DispositivoRespuesta>())!;

        var bajada = await api.ClienteDeLaCaja(dispositivo).GetFromJsonAsync<BajadaConGuia>($"/negocios/{negocioId}/caja/bajada?marca=0");

        Assert.True(bajada!.Negocio.GuiaPendiente);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Si_el_primer_dispositivo_es_solo_administrar_termina_sin_turno_y_registrar_una_caja_queda_primero(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);
        var n = $"/negocios/{negocioId}";
        await duena.PutAsJsonAsync($"{n}/guia/negocio", new { nombre = "Tienda", regimen = "General" });
        await duena.PostAsync($"{n}/guia/aviso-fel", null);
        await duena.PutAsJsonAsync($"{n}/usuarios/yo/pin", new { pin = "1990" });
        await duena.PostAsJsonAsync($"{n}/dispositivos", new { tipo = "SoloAdministrar" });

        var guia = await Guia(duena, negocioId);

        Assert.Empty(guia!.Pendientes);
        Assert.Equal("registrarCaja", guia.PrimerosPasos[0].Paso);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Primeros_pasos_se_marcan_solos_y_se_pueden_ocultar(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);
        var n = $"/negocios/{negocioId}";
        await duena.PostAsJsonAsync($"{n}/productos", new { nombre = "Lija", unidadBase = "pza", precio = 3m });
        await duena.PostAsJsonAsync($"{n}/usuarios", new { nombre = "Luis", pin = "4821" });
        await duena.PostAsync($"{n}/guia/pasos/impresora", null);
        await duena.PutAsJsonAsync($"{n}/guia/primeros-pasos", new { ocultos = true });

        var guia = await Guia(duena, negocioId);

        Assert.Equal(["productos", "impresora", "cajeros"], guia!.PrimerosPasos.Where(p => p.Hecho).Select(p => p.Paso));
        Assert.True(guia.PrimerosPasosOcultos);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_negocio_arranca_vacio_con_unidades_y_metodos_de_pago_encendidos(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocioId, duena) = await NegocioNuevo(api);

        var negocio = await duena.GetFromJsonAsync<NegocioDeGuia>($"/negocios/{negocioId}");
        var unidades = await duena.GetFromJsonAsync<List<UnidadDeGuia>>($"/negocios/{negocioId}/unidades");
        var productos = await duena.GetFromJsonAsync<List<ProductoCreado>>($"/negocios/{negocioId}/productos");

        Assert.Equal(["Efectivo", "Tarjeta", "Transferencia", "Fiado"], negocio!.MetodosPago.Where(m => m.Encendido && !m.PideComprobante).Select(m => m.Nombre));
        Assert.Empty(productos!);
        Assert.NotNull(unidades);
    }
}

public sealed record PasoDeGuia(string Paso, bool Hecho);

public sealed record EstadoDeGuia(List<string> Pendientes, List<PasoDeGuia> PrimerosPasos, bool PrimerosPasosOcultos);

public sealed record MetodoDeGuia(string Nombre, bool Encendido, bool PideComprobante);

public sealed record NegocioDeGuia(string Nombre, string Regimen, List<MetodoDeGuia> MetodosPago, bool GuiaPendiente);

public sealed record BajadaConGuia(NegocioDeGuia Negocio);

public sealed record UnidadDeGuia(string Codigo);
