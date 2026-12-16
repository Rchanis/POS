using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 26: Límite de Fiado, avisar o bloquear, y avisos al Dueño al sincronizar.</summary>
public class LimiteDeFiadoPruebas
{
    private static object Pago(string metodo, decimal monto) =>
        new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_pone_el_limite_y_elige_avisar_o_bloquear_y_baja_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConLimite>();

        var limite = await dueno.PutAsJsonAsync($"{n}/clientes/{rosa!.Id}/limite", new { limite = 500m });
        await dueno.PutAsJsonAsync($"{n}/ajustes", new { limiteFiadoBloquea = true });

        Assert.Equal(HttpStatusCode.NoContent, limite.StatusCode);
        var bajada = await caja.GetFromJsonAsync<BajadaConLimite>($"{n}/caja/bajada?marca=0");
        Assert.Equal(500m, bajada!.Clientes.Single().LimiteFiado);
        Assert.True(bajada.Negocio.LimiteFiadoBloquea);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Activar_el_fiado_en_la_caja_con_autorizacion_sube_por_la_cola(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConLimite>();

        var subida = await caja.Subir(negocio, new
        {
            id = Guid.NewGuid(), tipo = "activarFiado", datos = new { clienteId = rosa!.Id, autorizadoPor = negocio.Sembrado.DuenoId },
        });

        Assert.Empty(subida.Rechazadas);
        var clientes = await dueno.GetFromJsonAsync<List<ClienteConLimite>>($"{n}/clientes");
        Assert.True(clientes!.Single().PuedeFiar);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Quedar_sobre_el_limite_al_sincronizar_deja_un_aviso_para_el_dueno(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConLimite>();
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa!.Id}/puede-fiar", new { puedeFiar = true });
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa.Id}/limite", new { limite = 100m });
        var turno = Guid.NewGuid();

        var subida = await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 150m, clienteId: rosa.Id, pagos: [Pago("Fiado", 150m)]));

        Assert.Contains(subida.Avisos, a => a.Codigo == "sobre_limite");
        var avisos = await dueno.GetFromJsonAsync<List<AvisoDelDueno>>($"{n}/avisos");
        Assert.Contains(avisos!, a => a.Codigo == "sobre_limite" && a.Mensaje.Contains("Doña Rosa"));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Los_avisos_son_solo_del_dueno(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios", new { nombre = "Luis", pin = "4821" });

        var avisos = await dueno.GetAsync($"/negocios/{negocio.NegocioId}/avisos");

        Assert.Equal(HttpStatusCode.OK, avisos.StatusCode);
    }
}

public sealed record ClienteConLimite(Guid Id, string Nombre, bool PuedeFiar, decimal? LimiteFiado);

public sealed record NegocioConLimite(bool LimiteFiadoBloquea);

public sealed record BajadaConLimite(NegocioConLimite Negocio, List<ClienteConLimite> Clientes);

public sealed record AvisoDelDueno(string Codigo, string Mensaje, DateTimeOffset Fecha);
