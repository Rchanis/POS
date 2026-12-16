using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 06: la Caja sube sus Ventas por la cola de sincronización.</summary>
public class SubidaPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_subida_acepta_un_lote_y_el_dueno_ve_las_ventas_con_numero_fecha_y_total(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();

        var respuesta = await caja.Subir(negocio,
            Operaciones.AperturaTurno(turno, 100m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 15m, "2026-12-15T09:30:00-06:00"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", turno, 7.5m, "2026-12-15T09:45:00-06:00"));

        Assert.Equal(3, respuesta.Aceptadas.Count);
        var ventas = await dueno.GetFromJsonAsync<List<VentaResumen>>($"/negocios/{negocio.NegocioId}/ventas");
        Assert.Equal(["C1-0002", "C1-0001"], ventas!.Select(v => v.Numero));
        Assert.Equal(DateTimeOffset.Parse("2026-12-15T09:45:00-06:00"), ventas![0].FechaHora);
        Assert.Equal(7.5m, ventas[0].Total);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Subir_el_mismo_lote_dos_veces_no_duplica_ventas(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        var lote = new[] { Operaciones.AperturaTurno(turno, 0m), Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 15m) };

        await caja.Subir(negocio, lote);
        var otraVez = await caja.Subir(negocio, lote);

        Assert.Equal(2, otraVez.Aceptadas.Count);
        Assert.Single((await dueno.GetFromJsonAsync<List<VentaResumen>>($"/negocios/{negocio.NegocioId}/ventas"))!);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_servidor_nunca_recalcula_el_precio_cobrado(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var refresco = await api.CrearProducto(dueno, negocio.Sembrado, "Refresco", "pza", 7.50m);
        // El Dueño subió el precio, pero la Caja cobró con el precio que tenía.
        await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/productos/{refresco.Id}", new { nombre = "Refresco", precio = 9m });
        var turno = Guid.NewGuid();
        var venta = Guid.NewGuid();

        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(venta, "C1-0001", turno, 15m, productoId: refresco.Id, cantidad: 2, precio: 7.5m));

        var detalle = await dueno.GetFromJsonAsync<VentaDetalle>($"/negocios/{negocio.NegocioId}/ventas/{venta}");
        Assert.Equal(15m, detalle!.Total);
        Assert.Equal(7.5m, Assert.Single(detalle.Lineas).PrecioCobrado);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_operacion_desconocida_se_rechaza_con_motivo_sin_frenar_las_demas(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        var rara = Guid.NewGuid();

        var respuesta = await caja.Subir(negocio,
            new { id = rara, tipo = "teletransporte", datos = new { } },
            Operaciones.AperturaTurno(turno, 0m));

        Assert.Equal([turno], respuesta.Aceptadas);
        Assert.Equal(rara, Assert.Single(respuesta.Rechazadas).Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_lista_de_ventas_es_solo_del_dueno_con_sesion(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, caja) = await api.NegocioConCaja();

        var respuesta = await caja.GetAsync($"/negocios/{negocio.NegocioId}/ventas");

        Assert.Equal(HttpStatusCode.Unauthorized, respuesta.StatusCode);
    }
}

public sealed record VentaResumen(Guid Id, string Numero, DateTimeOffset FechaHora, decimal Total, string Estado);

public sealed record LineaDetalle(string Descripcion, decimal Cantidad, decimal PrecioCobrado, decimal Total);

public sealed record VentaDetalle(Guid Id, string Numero, decimal Total, List<LineaDetalle> Lineas);
