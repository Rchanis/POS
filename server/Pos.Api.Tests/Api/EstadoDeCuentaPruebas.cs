using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 28: Estado de cuenta, pantalla Fiados y desactivar Clientes.</summary>
public class EstadoDeCuentaPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private static object Abono(Guid turno, Guid cliente, decimal monto, string numero) => new
    {
        id = Guid.NewGuid(), tipo = "abono",
        datos = new { id = Guid.NewGuid(), turnoId = turno, clienteId = cliente, monto, metodo = "Efectivo", numero, fechaHora = DateTimeOffset.UtcNow },
    };

    private static async Task<Guid> Cliente(HttpClient dueno, string n, string nombre, string telefono, decimal? limite = null)
    {
        var id = (await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre, telefono })).Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await dueno.PutAsJsonAsync($"{n}/clientes/{id}/puede-fiar", new { puedeFiar = true });
        if (limite is not null) await dueno.PutAsJsonAsync($"{n}/clientes/{id}/limite", new { limite });
        return id;
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_estado_de_cuenta_trae_fiados_y_abonos_en_orden_con_el_saldo_despues(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await Cliente(dueno, n, "Doña Rosa", "55551234");
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 100m, clienteId: rosa, pagos: [Pago("Fiado", 100m)]),
            Abono(turno, rosa, 40m, "C1-0002"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", turno, 25m, clienteId: rosa, pagos: [Pago("Fiado", 25m)]));

        var cuenta = await dueno.GetFromJsonAsync<List<MovimientoDeCuentaVista>>($"{n}/clientes/{rosa}/cuenta");

        Assert.Equal(["fiado", "abono", "fiado"], cuenta!.Select(m => m.Tipo));
        Assert.Equal([100m, 60m, 85m], cuenta!.Select(m => m.SaldoDespues));
        Assert.Equal(["C1-0001", "C1-0002", "C1-0003"], cuenta!.Select(m => m.Numero));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Fiados_ordena_por_saldo_con_dias_desde_el_ultimo_abono_y_marca_los_que_pasaron_su_limite(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await Cliente(dueno, n, "Doña Rosa", "55551234", limite: 50m);
        var juan = await Cliente(dueno, n, "Juan", "44443333");
        await Cliente(dueno, n, "Pedro", "33332222");
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 80m, clienteId: rosa, pagos: [Pago("Fiado", 80m)]),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", turno, 200m, clienteId: juan, pagos: [Pago("Fiado", 200m)]),
            Abono(turno, juan, 10m, "C1-0003"));

        var fiados = await dueno.GetFromJsonAsync<List<FiadoVista>>($"{n}/fiados");

        Assert.Equal(["Juan", "Doña Rosa"], fiados!.Select(f => f.Nombre));
        Assert.Equal(0, fiados![0].DiasDesdeUltimoAbono);
        Assert.Null(fiados![1].DiasDesdeUltimoAbono);
        Assert.Equal([false, true], fiados!.Select(f => f.SobreLimite));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_cliente_con_saldo_no_se_borra_y_con_saldo_cero_se_desactiva_conservando_su_historial(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await Cliente(dueno, n, "Doña Rosa", "55551234");
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 50m, clienteId: rosa, pagos: [Pago("Fiado", 50m)]));

        var conSaldo = await dueno.DeleteAsync($"{n}/clientes/{rosa}");
        await caja.Subir(negocio, Abono(turno, rosa, 50m, "C1-0002"));
        var enCero = await dueno.DeleteAsync($"{n}/clientes/{rosa}");

        Assert.Equal(HttpStatusCode.Conflict, conSaldo.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, enCero.StatusCode);
        Assert.Empty((await dueno.GetFromJsonAsync<List<ClienteConSaldo>>($"{n}/clientes"))!);
        Assert.Equal(2, (await dueno.GetFromJsonAsync<List<MovimientoDeCuentaVista>>($"{n}/clientes/{rosa}/cuenta"))!.Count);
        var bajada = await caja.GetFromJsonAsync<BajadaConClientesActivos>($"{n}/caja/bajada?marca=0");
        Assert.False(bajada!.Clientes.Single().Activo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_estado_de_cuenta_y_fiados_son_del_dueno(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await Cliente(dueno, n, "Doña Rosa", "55551234");
        var cajero = await api.SesionDeCajero(negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await cajero.GetAsync($"{n}/fiados")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cajero.GetAsync($"{n}/clientes/{rosa}/cuenta")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cajero.DeleteAsync($"{n}/clientes/{rosa}")).StatusCode);
    }
}

public sealed record MovimientoDeCuentaVista(string Tipo, decimal Monto, decimal SaldoDespues, string? Numero, DateTimeOffset FechaHora);

public sealed record FiadoVista(Guid Id, string Nombre, decimal Saldo, int? DiasDesdeUltimoAbono, bool SobreLimite);

public sealed record ClienteActivo(Guid Id, bool Activo);

public sealed record BajadaConClientesActivos(List<ClienteActivo> Clientes);
