using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 08: apertura, movimientos y corte suben por la cola y quedan guardados.</summary>
public class TurnosPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Apertura_movimientos_y_corte_suben_y_el_dueno_ve_el_turno_cerrado(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();

        var respuesta = await caja.Subir(negocio,
            Operaciones.AperturaTurno(turno, 100m),
            OperacionesDeTurno.Movimiento(turno, "entrada", 50m, "Sencillo"),
            OperacionesDeTurno.Movimiento(turno, "salida", 20m, "Repartidor"),
            OperacionesDeTurno.Corte(turno, esperado: 130m, contado: 117.5m, seQueda: 100m));

        Assert.Equal(4, respuesta.Aceptadas.Count);
        var turnos = await dueno.GetFromJsonAsync<List<TurnoRespuesta>>($"/negocios/{negocio.NegocioId}/turnos");
        var cerrado = Assert.Single(turnos!);
        Assert.Equal(100m, cerrado.FondoInicial);
        Assert.Equal(negocio.Caja.Id, cerrado.CajaId);
        Assert.Equal((130m, 117.5m, -12.5m, 100m),
            (cerrado.Corte!.Esperado, cerrado.Corte.Contado, cerrado.Corte.Diferencia, cerrado.Corte.SeQueda));
        Assert.Equal([("entrada", 50m), ("salida", 20m)], cerrado.Movimientos.Select(m => (m.Tipo, m.Monto)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_corte_no_se_puede_reemplazar_con_otro(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m), OperacionesDeTurno.Corte(turno, 0m, 0m, 0m));

        var otro = await caja.Subir(negocio, OperacionesDeTurno.Corte(turno, 0m, 500m, 0m));

        Assert.Single(otro.Rechazadas);
        var cerrado = Assert.Single((await dueno.GetFromJsonAsync<List<TurnoRespuesta>>($"/negocios/{negocio.NegocioId}/turnos"))!);
        Assert.Equal(0m, cerrado.Corte!.Contado);
    }
}

public sealed record MovimientoRespuesta(string Tipo, decimal Monto, string Motivo);

public sealed record CorteRespuesta(decimal Esperado, decimal Contado, decimal Diferencia, decimal SeQueda);

public sealed record TurnoRespuesta(Guid Id, Guid CajaId, decimal FondoInicial, CorteRespuesta? Corte, List<MovimientoRespuesta> Movimientos);
