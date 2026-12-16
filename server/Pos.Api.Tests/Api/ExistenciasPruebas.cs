using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 18: Existencias en Unidad base, Entradas con Costo promedio e historial por Producto.</summary>
public class ExistenciasPruebas
{
    private static async Task<(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid Tubo, Guid Pieza)> TuboPvc(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Tubo PVC",
            unidadBase = "m",
            precio = 12m,
            presentaciones = new[] { new { nombre = "Pieza de 6 m", unidad = "pza", equivalencia = 6m, precio = 70m } },
        });
        return (api, negocio, dueno, caja, tubo.Id, tubo.Presentaciones.Single().Id);
    }

    private static async Task<HttpResponseMessage> Entrada(HttpClient cliente, NegocioConCaja negocio, params object[] lineas) =>
        await cliente.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/entradas",
            new { deQuien = "Distribuidora Tubos", nota = "Factura 123", lineas });

    private static async Task<ProductoConExistencias> Producto(HttpClient dueno, NegocioConCaja negocio, Guid id) =>
        (await dueno.GetFromJsonAsync<List<ProductoConExistencias>>($"/negocios/{negocio.NegocioId}/productos"))!.Single(p => p.Id == id);

    private static async Task VentaDe(NegocioConCaja negocio, HttpClient caja, Guid turno, Guid productoId, decimal cantidad,
        Guid? presentacionId = null, string unidad = "m")
    {
        var r = await caja.Subir(negocio, Operaciones.Venta(Guid.NewGuid(), $"C1-{Random.Shared.Next(1, 9999):0000}", turno, 70m,
            productoId: productoId, cantidad: cantidad, presentacionId: presentacionId, unidad: unidad));
        Assert.Empty(r.Rechazadas);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_entrada_en_piezas_sube_las_existencias_en_metros_y_fija_el_costo(string @base)
    {
        var (api, negocio, dueno, _, tubo, _) = await TuboPvc(@base);
        await using var _api = api;

        var respuesta = await Entrada(dueno, negocio, new { productoId = tubo, unidad = "pza", cantidad = 10m, costo = 48m });

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var producto = await Producto(dueno, negocio, tubo);
        Assert.Equal(60m, producto.Existencias);
        Assert.Equal(8m, producto.Costo);
        Assert.Equal(8m, producto.UltimoCosto);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_costo_se_promedia_y_la_equivalencia_real_corrige_la_cantidad(string @base)
    {
        var (api, negocio, dueno, _, tubo, _) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 60m, costo = 8m });

        // La pieza trajo 5.5 m de verdad: suben 4 × 5.5 = 22 m a Q55 la pieza (Q10 el metro).
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "pza", equivalencia = 5.5m, cantidad = 4m, costo = 55m });

        var producto = await Producto(dueno, negocio, tubo);
        Assert.Equal(82m, producto.Existencias);
        // (60 × 8 + 22 × 10) ÷ 82 = 700 ÷ 82 = 8.536585…
        Assert.Equal(8.5366m, Math.Round(producto.Costo!.Value, 4));
        Assert.Equal(10m, producto.UltimoCosto);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_entrada_en_una_unidad_estandar_convertible_se_convierte(string @base)
    {
        var (api, negocio, dueno, _, tubo, _) = await TuboPvc(@base);
        await using var _api = api;

        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "cm", cantidad = 250m, costo = 0.1m });

        var producto = await Producto(dueno, negocio, tubo);
        Assert.Equal(2.5m, producto.Existencias);
        Assert.Equal(10m, producto.Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_unidad_que_no_se_convierte_se_rechaza(string @base)
    {
        var (api, negocio, dueno, _, tubo, _) = await TuboPvc(@base);
        await using var _api = api;

        var respuesta = await Entrada(dueno, negocio, new { productoId = tubo, unidad = "kg", cantidad = 1m, costo = 1m });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
        Assert.Contains("unidad_no_convertible", await respuesta.Content.ReadAsStringAsync());
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Vender_una_presentacion_descuenta_su_equivalencia_y_guarda_el_costo_del_momento(string @base)
    {
        var (api, negocio, dueno, caja, tubo, pieza) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 60m, costo = 8m });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));

        await VentaDe(negocio, caja, turno, tubo, 2m, pieza, "pza");

        Assert.Equal(48m, (await Producto(dueno, negocio, tubo)).Existencias);
        var ventas = await dueno.GetFromJsonAsync<List<VentaConCosto>>($"/negocios/{negocio.NegocioId}/ventas");
        var venta = await dueno.GetFromJsonAsync<VentaConCosto>($"/negocios/{negocio.NegocioId}/ventas/{ventas!.Single().Id}");
        Assert.Equal(48m, venta!.Lineas!.Single().Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Con_existencias_en_cero_o_negativas_el_costo_de_la_entrada_reemplaza(string @base)
    {
        var (api, negocio, dueno, caja, tubo, _) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 10m, costo = 8m });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));
        await VentaDe(negocio, caja, turno, tubo, 15m);
        Assert.Equal(-5m, (await Producto(dueno, negocio, tubo)).Existencias);

        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 20m, costo = 11m });

        var producto = await Producto(dueno, negocio, tubo);
        Assert.Equal(15m, producto.Existencias);
        Assert.Equal(11m, producto.Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Dos_cajas_venden_las_ultimas_existencias_sin_conexion_y_ambas_ventas_valen(string @base)
    {
        var (api, negocio, dueno, caja1, tubo, _) = await TuboPvc(@base);
        await using var _api = api;
        var segunda = await api.RegistrarDispositivo(dueno, negocio.Sembrado, "Caja");
        var caja2 = api.ClienteDeLaCaja(segunda);
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 3m, costo = 8m });
        var (turno1, turno2) = (Guid.NewGuid(), Guid.NewGuid());

        // Las dos Cajas vendieron sin conexión los mismos 3 m; al volver el internet suben las dos.
        var r1 = await caja1.Subir(negocio, Operaciones.AperturaTurno(turno1, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno1, 36m, productoId: tubo, cantidad: 3m, unidad: "m"));
        var r2 = await caja2.Subir(negocio, Operaciones.AperturaTurno(turno2, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C2-0001", turno2, 36m, productoId: tubo, cantidad: 3m, unidad: "m"));

        Assert.Empty(r1.Rechazadas);
        Assert.Empty(r2.Rechazadas);
        Assert.Contains(r2.Avisos, a => a.Codigo == "existencias_negativas");
        Assert.Equal(-3m, (await Producto(dueno, negocio, tubo)).Existencias);
        Assert.Equal(2, (await dueno.GetFromJsonAsync<List<VentaConCosto>>($"/negocios/{negocio.NegocioId}/ventas"))!.Count);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_producto_sin_existencias_no_descuenta(string @base)
    {
        var (api, negocio, dueno, caja, _, _) = await TuboPvc(@base);
        await using var _api = api;
        var corte = await api.GuardarProductoCompleto(dueno, negocio, null,
            new { nombre = "Corte de llave", unidadBase = "pza", precio = 15m, llevaExistencias = false });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));

        await VentaDe(negocio, caja, turno, corte.Id, 2m, unidad: "pza");

        var producto = await Producto(dueno, negocio, corte.Id);
        Assert.Equal(0m, producto.Existencias);
        Assert.False(producto.LlevaExistencias);
        var historial = await dueno.GetFromJsonAsync<List<MovimientoDeInventario>>($"/negocios/{negocio.NegocioId}/productos/{corte.Id}/historial");
        Assert.Empty(historial!);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_historial_dice_quien_y_las_existencias_despues_de_cada_movimiento(string @base)
    {
        var (api, negocio, dueno, caja, tubo, pieza) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "pza", cantidad = 10m, costo = 48m });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m));
        await VentaDe(negocio, caja, turno, tubo, 1m, pieza, "pza");

        var historial = await dueno.GetFromJsonAsync<List<MovimientoDeInventario>>($"/negocios/{negocio.NegocioId}/productos/{tubo}/historial");

        Assert.Equal(["venta", "entrada"], historial!.Select(m => m.Tipo));
        Assert.Equal([-6m, 60m], historial!.Select(m => m.Cantidad));
        Assert.Equal([54m, 60m], historial!.Select(m => m.ExistenciasDespues));
        Assert.All(historial!, m => Assert.Equal("Don Beto", m.UsuarioNombre));
        Assert.Equal("Distribuidora Tubos", historial![1].DeQuien);
        Assert.Equal(8m, historial[1].Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Editar_el_producto_no_cambia_sus_existencias_ni_su_costo(string @base)
    {
        var (api, negocio, dueno, _, tubo, _) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 60m, costo = 8m });

        await api.GuardarProductoCompleto(dueno, negocio, tubo, new { precio = 13m });

        var producto = await Producto(dueno, negocio, tubo);
        Assert.Equal((60m, 8m), (producto.Existencias, producto.Costo));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_caja_no_baja_el_costo(string @base)
    {
        var (api, negocio, dueno, caja, tubo, _) = await TuboPvc(@base);
        await using var _api = api;
        await Entrada(dueno, negocio, new { productoId = tubo, unidad = "m", cantidad = 60m, costo = 8m });

        var bajada = await caja.GetFromJsonAsync<BajadaConExistencias>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");

        var producto = bajada!.Productos.Single();
        Assert.Equal(60m, producto.Existencias);
        Assert.Null(producto.Costo);
        Assert.Null(producto.UltimoCosto);
    }
}

public sealed record ProductoConExistencias(Guid Id, decimal Existencias, decimal? Costo, decimal? UltimoCosto, bool LlevaExistencias);

public sealed record BajadaConExistencias(List<ProductoConExistencias> Productos);

public sealed record LineaConCosto(decimal? Costo);

public sealed record VentaConCosto(Guid Id, List<LineaConCosto>? Lineas);

public sealed record MovimientoDeInventario(string Tipo, decimal Cantidad, decimal ExistenciasDespues, string UsuarioNombre, string? DeQuien, decimal? Costo);
