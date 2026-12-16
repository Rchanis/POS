using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 11: métodos de pago del Negocio y Comprobante.</summary>
public class MetodosPagoPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_negocio_arranca_con_efectivo_tarjeta_y_transferencia_sin_comprobante(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, caja) = await api.NegocioConCaja();

        var bajada = await caja.GetFromJsonAsync<BajadaConMetodos>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");

        Assert.Equal([("Efectivo", true, false), ("Tarjeta", true, false), ("Transferencia", true, false), ("Fiado", true, false)],
            bajada!.Negocio.MetodosPago.Select(m => (m.Nombre, m.Encendido, m.PideComprobante)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_enciende_apaga_y_pide_comprobante_por_metodo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var respuesta = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/metodos-pago", new[]
        {
            new { nombre = "Efectivo", encendido = true, pideComprobante = false },
            new { nombre = "Tarjeta", encendido = false, pideComprobante = false },
            new { nombre = "Transferencia", encendido = true, pideComprobante = true },
        });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var bajada = await caja.GetFromJsonAsync<BajadaConMetodos>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal([("Efectivo", true, false), ("Tarjeta", false, false), ("Transferencia", true, true)],
            bajada!.Negocio.MetodosPago.Select(m => (m.Nombre, m.Encendido, m.PideComprobante)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_efectivo_no_se_puede_apagar(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var respuesta = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/metodos-pago",
            new[] { new { nombre = "Efectivo", encendido = false, pideComprobante = false } });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_comprobante_sube_con_la_venta_y_el_dueno_lo_ve(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        var ventaId = Guid.NewGuid();
        var venta = System.Text.Json.Nodes.JsonNode.Parse(System.Text.Json.JsonSerializer.Serialize(
            Operaciones.Venta(ventaId, "C1-0001", turno, 50m), Pos.Api.Repositorios.Json.Opciones))!;
        venta["datos"]!["pagos"] = System.Text.Json.Nodes.JsonNode.Parse(
            """[{"metodo":"Transferencia","monto":50,"recibido":null,"comprobante":{"referencia":"998877","foto":"AQID"}}]""");

        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m), venta);

        var detalle = await dueno.GetFromJsonAsync<VentaConPagos>($"/negocios/{negocio.NegocioId}/ventas/{ventaId}");
        var pago = Assert.Single(detalle!.Pagos);
        Assert.Equal(("998877", "AQID"), (pago.Comprobante!.Referencia, pago.Comprobante.Foto));
    }
}

public sealed record MetodoPagoRespuesta(string Nombre, bool Encendido, bool PideComprobante);

public sealed record NegocioConMetodos(Guid Id, List<MetodoPagoRespuesta> MetodosPago);

public sealed record BajadaConMetodos(NegocioConMetodos Negocio);

public sealed record ComprobanteRespuesta(string? Referencia, string? Foto);

public sealed record PagoRespuesta(string Metodo, decimal Monto, ComprobanteRespuesta? Comprobante);

public sealed record VentaConPagos(Guid Id, List<PagoRespuesta> Pagos);
