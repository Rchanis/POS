using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Tickets 41 y 42: Reportes del Dueño (Resumen de ventas, Más vendidos, Ganancia) con periodo, filtros y Excel.</summary>
public class ReportesPruebas
{
    private static object Pago(string metodo, decimal monto) => new { metodo, monto, recibido = (decimal?)null, comprobante = (object?)null };

    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Turno, Guid Rosa)
    {
        public string N => $"/negocios/{Negocio.NegocioId}";

        public Task<ResumenDeVentas?> Resumen(string consulta = "desde=2026-12-15&hasta=2026-12-15") =>
            Dueno.GetFromJsonAsync<ResumenDeVentas>($"{N}/reportes/resumen?{consulta}");
    }

    private static async Task<Escenario> Armar(string @base)
    {
        var api = new ApiDePrueba(@base);
        api.Reloj.Fijar(DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"));
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var rosa = (await (await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" }))
            .Content.ReadFromJsonAsync<ClienteConSaldo>())!.Id;
        await dueno.PutAsJsonAsync($"{n}/clientes/{rosa}/puede-fiar", new { puedeFiar = true });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));
        return new Escenario(api, negocio, dueno, caja, turno, rosa);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_efectivo_del_resumen_ya_viene_neto_del_vuelto_desde_la_Caja(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        // La Caja manda el efectivo aplicado (Q100) y aparte lo recibido (Q150) y el vuelto (Q50).
        await e.Caja.Subir(e.Negocio, Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 100m,
            pagos: [new { metodo = "Efectivo", monto = 100m, recibido = (decimal?)150m, comprobante = (object?)null }], vuelto: 50m));

        var resumen = await e.Resumen();

        Assert.Equal([("Efectivo", 100m)], resumen!.PorMetodo.Select(m => (m.Metodo, m.Total)));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_resumen_suma_ventas_resta_devoluciones_y_aparte_lo_cobrado_de_fiados(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var conDevolucion = Guid.NewGuid();
        var anulada = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio,
            Operaciones.Venta(conDevolucion, "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00", cantidad: 2, precio: 50m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 50m, "2026-12-15T10:00:00-06:00", pagos: [Pago("Tarjeta", 50m)]),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", e.Turno, 30m, "2026-12-15T11:00:00-06:00", clienteId: e.Rosa, pagos: [Pago("Fiado", 30m)]),
            Operaciones.Venta(anulada, "C1-0004", e.Turno, 70m, "2026-12-15T12:00:00-06:00"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0005", e.Turno, 999m, "2026-12-16T09:00:00-06:00"),
            new
            {
                id = Guid.NewGuid(), tipo = "abono",
                datos = new { id = Guid.NewGuid(), turnoId = e.Turno, clienteId = e.Rosa, monto = 20m, metodo = "Efectivo", numero = "C1-0006", fechaHora = "2026-12-15T13:00:00-06:00" },
            });
        var duenoId = e.Negocio.Sembrado.DuenoId;
        await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{anulada}/anular", new { motivo = "Error", autorizadoPor = duenoId });
        await e.Dueno.PostAsJsonAsync($"{e.N}/ventas/{conDevolucion}/devoluciones", new
        {
            turnoId = e.Turno, metodo = "Efectivo", autorizadoPor = duenoId, lineas = new[] { new { indice = 0, cantidad = 1m, destino = "existencias" } },
        });

        var resumen = await e.Resumen();

        Assert.Equal((180m, 50m, 130m, 3), (resumen!.Ventas, resumen.Devoluciones, resumen.VentasNetas, resumen.NumeroDeVentas));
        Assert.Equal([("Efectivo", 100m), ("Fiado", 30m), ("Tarjeta", 50m)], resumen.PorMetodo.Select(m => (m.Metodo, m.Total)).OrderBy(m => m.Metodo));
        Assert.Equal(20m, resumen.CobradoDeFiados);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Se_filtra_por_caja_y_por_cajero(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var luis = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio,
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00", usuarioId: luis),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 40m, "2026-12-15T10:00:00-06:00"));

        var deLuis = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&usuarioId={luis}");
        var deLaCaja = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&cajaId={e.Negocio.Caja.Id}");
        var deOtraCaja = await e.Resumen($"desde=2026-12-15&hasta=2026-12-15&cajaId={Guid.NewGuid()}");

        Assert.Equal(100m, deLuis!.Ventas);
        Assert.Equal(140m, deLaCaja!.Ventas);
        Assert.Equal(0m, deOtraCaja!.Ventas);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Avisa_que_caja_tiene_ventas_sin_subir(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.GetAsync($"{e.N}/caja/bajada?marca=0&pendientes=3");

        var resumen = await e.Resumen();

        var aviso = resumen!.SinSincronizar.Single();
        Assert.Equal((e.Negocio.Caja.Nombre, 3), (aviso.Caja, aviso.Pendientes));
        Assert.Equal(DateTimeOffset.Parse("2026-12-15T18:00:00-06:00"), aviso.UltimaSincronizacion);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_caja_con_turno_abierto_que_no_sincroniza_hace_rato_tambien_avisa(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.GetAsync($"{e.N}/caja/bajada?marca=0&pendientes=0");
        var alDia = await e.Resumen();
        e.Api.Reloj.Adelantar(TimeSpan.FromMinutes(30));

        var atrasada = await e.Resumen();

        Assert.Empty(alDia!.SinSincronizar);
        Assert.Single(atrasada!.SinSincronizar);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_resumen_se_descarga_en_excel(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        await e.Caja.Subir(e.Negocio, Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 100m, "2026-12-15T09:00:00-06:00"));

        var respuesta = await e.Dueno.GetAsync($"{e.N}/reportes/resumen?desde=2026-12-15&hasta=2026-12-15&formato=xlsx");

        Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", respuesta.Content.Headers.ContentType?.MediaType);
        Assert.Contains("Ventas netas", await TextoDeLaHoja(respuesta));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_ve_reportes(string @base)
    {
        var e = await Armar(@base);
        await using var _ = e.Api;
        var luis = await e.Api.SesionDeCajero(e.Negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"{e.N}/reportes/resumen?desde=2026-12-15&hasta=2026-12-15")).StatusCode);
    }

    /// <summary>Tubo a Q8 el metro (Entrada de piezas de 6 m a Q48), con Unidad de almacén "pieza"; Cemento sin Costo.</summary>
    private static async Task<Escenario> ConCostos(string @base)
    {
        var e = await Armar(@base);
        var tubo = await e.Api.GuardarProductoCompleto(e.Dueno, e.Negocio, null, new
        {
            nombre = "Tubo PVC", unidadBase = "m", precio = 12m,
            presentaciones = new[] { new { nombre = "Pieza de 6 m", unidad = "pza", equivalencia = 6m, precio = 70m } },
            unidadAlmacen = new { nombre = "pieza", plural = "piezas", equivalencia = 6m },
        });
        var cemento = await e.Api.CrearProducto(e.Dueno, e.Negocio.Sembrado, "Cemento", "pza", 50m);
        await e.Dueno.PostAsJsonAsync($"{e.N}/entradas", new { lineas = new[] { new { productoId = tubo.Id, unidad = "pza", cantidad = 10m, costo = 48m } } });
        await e.Caja.Subir(e.Negocio,
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", e.Turno, 36m, "2026-12-15T09:00:00-06:00", productoId: tubo.Id, cantidad: 3, precio: 12m, unidad: "m"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0002", e.Turno, 70m, "2026-12-15T10:00:00-06:00", productoId: tubo.Id, cantidad: 1, precio: 70m,
                presentacionId: tubo.Presentaciones.Single().Id, unidad: "pza"),
            Operaciones.Venta(Guid.NewGuid(), "C1-0003", e.Turno, 100m, "2026-12-15T11:00:00-06:00", productoId: cemento.Id, cantidad: 2, precio: 50m));
        return e;
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Mas_vendidos_suma_las_presentaciones_a_su_producto_en_unidad_base_y_de_almacen(string @base)
    {
        var e = await ConCostos(@base);
        await using var _ = e.Api;

        var porMonto = await e.Dueno.GetFromJsonAsync<List<ProductoVendido>>($"{e.N}/reportes/mas-vendidos?desde=2026-12-15&hasta=2026-12-15&orden=monto");
        var porGanancia = await e.Dueno.GetFromJsonAsync<List<ProductoVendido>>($"{e.N}/reportes/mas-vendidos?desde=2026-12-15&hasta=2026-12-15&orden=ganancia");

        Assert.Equal(["Tubo PVC", "Cemento"], porMonto!.Select(p => p.Nombre));
        var tubo = porMonto![0];
        Assert.Equal((106m, 34m, 9m, "m", 1.5m, "piezas"), (tubo.Monto, tubo.Ganancia, tubo.CantidadBase, tubo.UnidadBase, tubo.CantidadAlmacen, tubo.UnidadAlmacen));
        Assert.Null(porMonto[1].Ganancia);
        Assert.Equal(["Tubo PVC", "Cemento"], porGanancia!.Select(p => p.Nombre));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_ganancia_resta_el_costo_guardado_y_muestra_aparte_las_lineas_sin_costo(string @base)
    {
        var e = await ConCostos(@base);
        await using var _ = e.Api;

        var ganancia = await e.Dueno.GetFromJsonAsync<ReporteGanancia>($"{e.N}/reportes/ganancia?desde=2026-12-15&hasta=2026-12-15");

        Assert.Equal((106m, 72m, 34m), (ganancia!.VentasConCosto, ganancia.Costo, ganancia.Ganancia));
        var sinCosto = ganancia.SinCosto.Single();
        Assert.Equal(("C1-0003", "Refresco", 100m), (sinCosto.VentaNumero, sinCosto.Descripcion, sinCosto.Total));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Mas_vendidos_y_ganancia_se_descargan_en_excel(string @base)
    {
        var e = await ConCostos(@base);
        await using var _ = e.Api;

        var masVendidos = await e.Dueno.GetAsync($"{e.N}/reportes/mas-vendidos?desde=2026-12-15&hasta=2026-12-15&formato=xlsx");
        var ganancia = await e.Dueno.GetAsync($"{e.N}/reportes/ganancia?desde=2026-12-15&hasta=2026-12-15&formato=xlsx");

        Assert.Contains("Tubo PVC", await TextoDeLaHoja(masVendidos));
        Assert.Contains("Sin Costo", await TextoDeLaHoja(ganancia));
    }

    public static async Task<string> TextoDeLaHoja(HttpResponseMessage respuesta)
    {
        using var zip = new ZipArchive(new MemoryStream(await respuesta.Content.ReadAsByteArrayAsync()));
        using var lector = new StreamReader(zip.GetEntry("xl/worksheets/sheet1.xml")!.Open());
        return await lector.ReadToEndAsync();
    }
}

public sealed record TotalPorMetodo(string Metodo, decimal Total);

public sealed record CajaSinSincronizar(Guid CajaId, string Caja, DateTimeOffset? UltimaSincronizacion, int Pendientes);

public sealed record ResumenDeVentas(
    decimal Ventas, decimal Devoluciones, decimal VentasNetas, int NumeroDeVentas, List<TotalPorMetodo> PorMetodo, decimal CobradoDeFiados,
    List<CajaSinSincronizar> SinSincronizar);

public sealed record ProductoVendido(
    string Nombre, decimal Monto, decimal? Ganancia, decimal CantidadBase, string UnidadBase, decimal? CantidadAlmacen, string? UnidadAlmacen);

public sealed record LineaSinCosto(string VentaNumero, string Descripcion, decimal Total);

public sealed record ReporteGanancia(decimal VentasConCosto, decimal Costo, decimal Ganancia, List<LineaSinCosto> SinCosto);
