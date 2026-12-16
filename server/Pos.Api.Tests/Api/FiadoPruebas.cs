using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 25: Venta al Fiado y el Saldo del Cliente.</summary>
public class FiadoPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private static async Task<(ApiDePrueba, NegocioConCaja, HttpClient, HttpClient, Guid)> ConCliente(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var rosa = await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>();
        return (api, negocio, dueno, caja, rosa!.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_activa_puede_fiar(string @base)
    {
        var (api, negocio, dueno, _, rosa) = await ConCliente(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";

        var respuesta = await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });

        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        var clientes = await dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"{n}/clientes");
        Assert.True(clientes!.Single().PuedeFiar);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_saldo_sube_con_la_parte_fiada_al_llegar_la_venta_y_baja_a_la_caja(string @base)
    {
        var (api, negocio, dueno, caja, rosa) = await ConCliente(@base);
        await using var _a = api;
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });
        var turno = Guid.NewGuid();

        var subida = await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 100m, clienteId: rosa, pagos: [Pago("Efectivo", 40m), Pago("Fiado", 60m)]),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", turno, 25m, clienteId: rosa, pagos: [Pago("Fiado", 25m)]));

        Assert.Empty(subida.Rechazadas);
        var bajada = await caja.GetFromJsonAsync<BajadaConClientesYSaldo>($"{n}/caja/bajada?marca=0");
        var cliente = bajada!.Clientes.Single();
        Assert.Equal(85m, cliente.Saldo);
        Assert.NotNull(cliente.SaldoAl);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_venta_fiada_sin_cliente_se_rechaza(string @base)
    {
        var (api, negocio, _, caja, _) = await ConCliente(@base);
        await using var _a = api;
        var turno = Guid.NewGuid();

        var subida = await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 50m, pagos: [Pago("Fiado", 50m)]));

        Assert.Contains("Cliente", Assert.Single(subida.Rechazadas).Motivo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Si_el_dueno_le_quito_el_fiado_mientras_la_caja_estaba_sin_conexion_la_venta_vale_y_avisa(string @base)
    {
        var (api, negocio, _, caja, rosa) = await ConCliente(@base);
        await using var _a = api;
        var turno = Guid.NewGuid();

        var subida = await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 50m, clienteId: rosa, pagos: [Pago("Fiado", 50m)]));

        Assert.Empty(subida.Rechazadas);
        Assert.Contains(subida.Avisos, a => a.Codigo == "fiado_sin_permiso");
    }
}

public sealed record ClienteConSaldo(Guid Id, string Nombre, bool PuedeFiar, decimal Saldo, DateTimeOffset? SaldoAl);

public sealed record BajadaConClientesYSaldo(List<ClienteConSaldo> Clientes);
