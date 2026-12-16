using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 45: Dar de baja un dispositivo, Reemplazar Caja y Corte forzado.</summary>
public class BajaYReemplazoPruebas
{
    private static async Task<(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Turno)> ConTurnoAbierto(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 100m),
            // Pagó con Q100 y se le dieron Q50 de vuelto: la Caja manda el efectivo ya neto.
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 50m, "2026-12-15T09:00:00-06:00",
                pagos: [new { metodo = "Efectivo", monto = 50m, recibido = (decimal?)100m, comprobante = (object?)null }], vuelto: 50m),
            OperacionesDeTurno.Movimiento(turno, "salida", 20m, "Hielo"));
        await caja.GetAsync($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0&pendientes=0");
        return (api, negocio, dueno, caja, turno);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_pantalla_muestra_la_ultima_sincronizacion_y_el_ultimo_ticket_recibido(string @base)
    {
        var (api, negocio, dueno, _, _) = await ConTurnoAbierto(@base);
        await using var _a = api;

        var lista = await dueno.GetFromJsonAsync<List<DispositivoEnLista>>($"/negocios/{negocio.NegocioId}/dispositivos");

        var caja = lista!.Single();
        Assert.Equal(("C1-0001", DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"), false), (caja.UltimoTicket, caja.UltimaSincronizacion, caja.DadoDeBaja));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Dado_de_baja_sube_lo_pendiente_marcado_y_al_bajar_recibe_la_orden_de_borrar_sus_datos(string @base)
    {
        var (api, negocio, dueno, caja, turno) = await ConTurnoAbierto(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var baja = await dueno.PostAsync($"{n}/dispositivos/{negocio.Caja.Id}/baja", null);
        var tarde = Guid.NewGuid();
        var subida = await caja.Subir(negocio, Operaciones.Venta(tarde, "C1-0002", turno, 30m, "2026-12-15T10:00:00-06:00"));
        var bajada = await caja.GetAsync($"{n}/caja/bajada?marca=0&pendientes=0");

        Assert.Equal(HttpStatusCode.NoContent, baja.StatusCode);
        Assert.Empty(subida.Rechazadas);
        var venta = await dueno.GetFromJsonAsync<VentaConMarcas>($"{n}/ventas/{tarde}");
        Assert.Contains("subida desde un dispositivo dado de baja", venta!.Marcas);
        Assert.Equal(HttpStatusCode.Gone, bajada.StatusCode);
        Assert.Equal("dado_de_baja", (await bajada.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Reemplazar_caja_hereda_nombre_y_diseno_con_serie_nueva_y_no_choca_con_ventas_viejas_que_suben_tarde(string @base)
    {
        var (api, negocio, dueno, vieja, turno) = await ConTurnoAbierto(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PutAsJsonAsync($"{n}/dispositivos/{negocio.Caja.Id}", new { nombre = "Mostrador" });
        await dueno.PutAsJsonAsync($"{n}/dispositivos/{negocio.Caja.Id}/diseno", new { tipo = "Lista", tamano = "Grande", mostrarExistencias = true, orden = Array.Empty<Guid>() });

        var respuesta = await dueno.PostAsync($"{n}/dispositivos/{negocio.Caja.Id}/reemplazar", null);
        var nueva = (await respuesta.Content.ReadFromJsonAsync<CajaDeReemplazo>())!;
        var cajaNueva = api.ClienteDeLaCaja(new DispositivoRespuesta(nueva.Id, nueva.Tipo, nueva.Nombre, nueva.Serie, nueva.Token));
        var turnoNuevo = Guid.NewGuid();
        var deLaNueva = await cajaNueva.Subir(negocio, Operaciones.AperturaTurno(turnoNuevo, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1B-0001", turnoNuevo, 70m, "2026-12-15T19:00:00-06:00"));
        var deLaVieja = await vieja.Subir(negocio, Operaciones.Venta(Guid.NewGuid(), "C1-0002", turno, 30m, "2026-12-15T11:00:00-06:00"));

        Assert.Equal(("Mostrador", "C1B", "Lista"), (nueva.Nombre, nueva.Serie, nueva.Diseno!.Tipo));
        Assert.Empty(deLaNueva.Rechazadas);
        Assert.Empty(deLaVieja.Rechazadas);
        var numeros = (await dueno.GetFromJsonAsync<List<VentaListada>>($"{n}/ventas"))!.Select(v => v.Numero).OrderBy(x => x);
        Assert.Equal(["C1-0001", "C1-0002", "C1B-0001"], numeros);
        var lista = await dueno.GetFromJsonAsync<List<DispositivoEnLista>>($"{n}/dispositivos");
        Assert.True(lista!.Single(d => d.Id == negocio.Caja.Id).DadoDeBaja);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Corte_forzado_del_turno_que_quedo_abierto_con_lo_que_quedo_en_la_gaveta(string @base)
    {
        var (api, negocio, dueno, _, turno) = await ConTurnoAbierto(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PostAsync($"{n}/dispositivos/{negocio.Caja.Id}/baja", null);

        var respuesta = await dueno.PostAsJsonAsync($"{n}/turnos/{turno}/corte-forzado", new { contado = 125m, nota = "Celular perdido" });
        var otraVez = await dueno.PostAsJsonAsync($"{n}/turnos/{turno}/corte-forzado", new { contado = 125m });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var corte = (await respuesta.Content.ReadFromJsonAsync<CorteForzado>())!;
        Assert.Equal((130m, 125m, -5m, true), (corte.Esperado, corte.Contado, corte.Diferencia, corte.Forzado));
        Assert.Equal(HttpStatusCode.Conflict, otraVez.StatusCode);
        var turnos = await dueno.GetFromJsonAsync<List<TurnoConNotas>>($"{n}/turnos");
        Assert.Equal(["Celular perdido"], turnos!.Single().NotasDelCorte.Select(x => x.Texto));
    }
}

public sealed record DispositivoEnLista(Guid Id, string Nombre, string? Serie, DateTimeOffset? UltimaSincronizacion, string? UltimoTicket, bool DadoDeBaja);

public sealed record DisenoDeLaCaja(string Tipo);

public sealed record CajaDeReemplazo(Guid Id, string Tipo, string Nombre, string? Serie, DisenoDeLaCaja? Diseno, string? Token);

public sealed record VentaConMarcas(List<string> Marcas);

public sealed record CorteForzado(decimal Esperado, decimal Contado, decimal Diferencia, bool Forzado);

public sealed record NotaEnTurno(string Texto);

public sealed record TurnoConNotas(List<NotaEnTurno> NotasDelCorte);
