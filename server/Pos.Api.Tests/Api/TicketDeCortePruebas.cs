using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 36: el corte guarda su desglose por Cajero y el Dueño le agrega notas sin editarlo.</summary>
public class TicketDeCortePruebas
{
    private static object CorteConDesglose(Guid turno) => new
    {
        id = Guid.NewGuid(), tipo = "corteCaja",
        datos = new
        {
            id = Guid.NewGuid(), turnoId = turno, fechaHora = "2026-12-15T18:00:00-06:00", fondoInicial = 100m,
            esperado = 400m, contado = 395m, diferencia = -5m, seQueda = 100m,
            abiertoEn = "2026-12-15T08:00:00-06:00", entradas = 20m, salidas = 5m,
            anuladas = new { cantidad = 1, total = 100m }, primerTicket = "C1-0001", ultimoTicket = "C1-0004",
            porCajero = new[] { new { usuarioId = Guid.NewGuid(), nombre = "Luis", ventas = 3, total = 300m } },
        },
    };

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_ve_el_desglose_por_cajero_y_agrega_notas_sin_editar_el_corte(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 100m), CorteConDesglose(turno));

        var nota = await dueno.PostAsJsonAsync($"{n}/turnos/{turno}/notas", new { nota = "Faltaron Q5, Luis los repone" });

        Assert.Equal(HttpStatusCode.NoContent, nota.StatusCode);
        var turnos = await dueno.GetFromJsonAsync<List<TurnoConCorte>>($"{n}/turnos");
        var t = turnos!.Single();
        Assert.Equal(("Luis", 3, 300m), (t.Corte!.PorCajero.Single().Nombre, t.Corte.PorCajero.Single().Ventas, t.Corte.PorCajero.Single().Total));
        Assert.Equal(("C1-0001", "C1-0004", -5m), (t.Corte.PrimerTicket, t.Corte.UltimoTicket, t.Corte.Diferencia));
        Assert.Equal("Faltaron Q5, Luis los repone", t.NotasDelCorte.Single().Texto);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Las_notas_son_del_dueno_y_solo_en_turnos_cortados(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 100m));
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        var sinCorte = await dueno.PostAsJsonAsync($"{n}/turnos/{turno}/notas", new { nota = "x" });
        var cajero = await luis.PostAsJsonAsync($"{n}/turnos/{turno}/notas", new { nota = "x" });

        Assert.Equal(HttpStatusCode.Conflict, sinCorte.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, cajero.StatusCode);
    }
}

public sealed record CajeroEnCorte(string Nombre, int Ventas, decimal Total);

public sealed record CorteVista(decimal Diferencia, string? PrimerTicket, string? UltimoTicket, List<CajeroEnCorte> PorCajero);

public sealed record NotaVista(string Texto);

public sealed record TurnoConCorte(Guid Id, CorteVista? Corte, List<NotaVista> NotasDelCorte);
