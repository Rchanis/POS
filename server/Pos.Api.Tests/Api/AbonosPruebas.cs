using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 27: Abonos y Saldo a favor.</summary>
public class AbonosPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private static object Abono(Guid turno, Guid cliente, decimal monto, string numero = "C1-0002", string metodo = "Efectivo") => new
    {
        id = Guid.NewGuid(), tipo = "abono",
        datos = new { id = Guid.NewGuid(), turnoId = turno, clienteId = cliente, monto, metodo, numero, fechaHora = DateTimeOffset.UtcNow },
    };

    private static async Task<(ApiDePrueba, NegocioConCaja, HttpClient, HttpClient, Guid, Guid)> ConDeuda(string @base, decimal deuda)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = (await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, deuda, clienteId: rosa, pagos: [Pago("Fiado", deuda)]));
        return (api, negocio, dueno, caja, rosa, turno);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_abono_baja_el_saldo_y_queda_en_el_turno(string @base)
    {
        var (api, negocio, dueno, caja, rosa, turno) = await ConDeuda(@base, 100m);
        await using var _a = api;

        var subida = await caja.Subir(negocio, Abono(turno, rosa, 30m));

        Assert.Empty(subida.Rechazadas);
        var clientes = await dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"/negocios/{negocio.NegocioId}/clientes");
        Assert.Equal(70m, clientes!.Single().Saldo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_abono_sin_conexion_mayor_que_el_saldo_deja_saldo_a_favor_y_avisa(string @base)
    {
        var (api, negocio, dueno, caja, rosa, turno) = await ConDeuda(@base, 100m);
        await using var _a = api;

        var subida = await caja.Subir(negocio, Abono(turno, rosa, 150m));

        Assert.Empty(subida.Rechazadas);
        Assert.Contains(subida.Avisos, a => a.Codigo == "saldo_a_favor");
        var clientes = await dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"/negocios/{negocio.NegocioId}/clientes");
        Assert.Equal(-50m, clientes!.Single().Saldo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_saldo_a_favor_se_usa_en_el_siguiente_fiado(string @base)
    {
        var (api, negocio, dueno, caja, rosa, turno) = await ConDeuda(@base, 100m);
        await using var _a = api;

        await caja.Subir(negocio, Abono(turno, rosa, 150m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", turno, 80m, clienteId: rosa, pagos: [Pago("Fiado", 80m)]));

        var clientes = await dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"/negocios/{negocio.NegocioId}/clientes");
        Assert.Equal(30m, clientes!.Single().Saldo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_abono_de_un_cliente_que_no_existe_o_sin_monto_se_rechaza(string @base)
    {
        var (api, negocio, _, caja, rosa, turno) = await ConDeuda(@base, 100m);
        await using var _a = api;

        var subida = await caja.Subir(negocio, Abono(turno, Guid.NewGuid(), 10m), Abono(turno, rosa, 0m));

        Assert.Equal(2, subida.Rechazadas.Count);
    }
}
