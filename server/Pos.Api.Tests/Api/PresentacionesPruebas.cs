using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 12: Presentaciones, Unidad de almacén y Unidades de medida propias.</summary>
public class PresentacionesPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_presentacion_en_unidad_estandar_llena_la_equivalencia_sola(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        // Carne por libra que llega en kilos: 1 kg = 2.20462 lb.
        var carne = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Carne de res", unidadBase = "lb", precio = 28m,
            presentaciones = new[] { new { unidad = "kg", precio = 60m, codigo = "750100" } },
        });

        var kilo = Assert.Single(carne.Presentaciones);
        Assert.Equal(2.20462m, Math.Round(kilo.Equivalencia, 5));
        Assert.Equal("kg", kilo.Unidad.Codigo);
        Assert.Equal("750100", kilo.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_presentacion_sin_conversion_estandar_pide_la_equivalencia(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var sinEquivalencia = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", new
        {
            nombre = "Tubo PVC", unidadBase = "m", precio = 12m,
            presentaciones = new[] { new { unidad = "pza", precio = 72m } },
        });
        Assert.Equal(HttpStatusCode.BadRequest, sinEquivalencia.StatusCode);

        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Tubo PVC", unidadBase = "m", precio = 12m,
            presentaciones = new[] { new { unidad = "pza", nombre = "Pieza de 6 m", equivalencia = 6m, precio = 70m } },
        });
        Assert.Equal((6m, 70m, "Pieza de 6 m"), (tubo.Presentaciones[0].Equivalencia, tubo.Presentaciones[0].Precio, tubo.Presentaciones[0].Nombre));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_presentacion_sin_precio_toma_el_sugerido_base_por_equivalencia(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var refresco = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Refresco", unidadBase = "pza", precio = 7.5m,
            presentaciones = new[] { new { unidad = "pza", nombre = "Fardo de 12", equivalencia = 12m } },
        });

        Assert.Equal(90m, refresco.Presentaciones[0].Precio);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Unidad_de_almacen_opcional_con_su_equivalencia(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var clavo = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Clavo 2\"", unidadBase = "lb", precio = 8m,
            unidadAlmacen = new { nombre = "caja", plural = "cajas", equivalencia = 50m },
        });

        Assert.Equal(("caja", 50m), (clavo.UnidadAlmacen!.Nombre, clavo.UnidadAlmacen.Equivalencia));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_crea_unidades_propias_y_bajan_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var creada = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/unidades",
            new { codigo = "prc", nombre = "porción", plural = "porciones", decimales = 0 });
        Assert.Equal(HttpStatusCode.Created, creada.StatusCode);
        var lasana = await api.GuardarProductoCompleto(dueno, negocio, null, new
        {
            nombre = "Lasaña", unidadBase = "prc", precio = 35m,
            presentaciones = new[] { new { unidad = "pza", nombre = "Bandeja entera", equivalencia = 8m, precio = 250m } },
        });

        Assert.Equal("porción", lasana.UnidadBase.Nombre);
        var bajada = await caja.GetFromJsonAsync<BajadaConUnidades>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal(("prc", 0), (bajada!.Unidades.Single().Codigo, bajada.Unidades.Single().Decimales));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_unidad_propia_no_puede_repetir_el_codigo_de_otra_ni_pasar_de_3_decimales(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var repetida = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/unidades",
            new { codigo = "lb", nombre = "libra mía", plural = "libras", decimales = 0 });
        var decimales = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/unidades",
            new { codigo = "x", nombre = "x", plural = "x", decimales = 4 });

        Assert.Equal(HttpStatusCode.BadRequest, repetida.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, decimales.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_unidad_base_se_cambia_mientras_no_haya_movimientos(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo", unidadBase = "pza", precio = 72m });

        var cambiado = await api.GuardarProductoCompleto(dueno, negocio, tubo.Id, new { nombre = "Tubo", unidadBase = "m", precio = 12m });
        Assert.Equal("m", cambiado.UnidadBase.Codigo);

        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 12m, productoId: tubo.Id));
        var otraVez = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/productos/{tubo.Id}",
            new { nombre = "Tubo", unidadBase = "pza", precio = 72m });

        Assert.Equal(HttpStatusCode.BadRequest, otraVez.StatusCode);
        Assert.Equal("unidad_base_fija", (await otraVez.Content.ReadFromJsonAsync<ErrorRespuesta>())!.Codigo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Los_cambios_bajan_a_la_caja_en_la_siguiente_sincronizacion(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var tubo = await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Tubo", unidadBase = "m", precio = 12m });
        var primera = await caja.GetFromJsonAsync<BajadaConProductos>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");

        await api.GuardarProductoCompleto(dueno, negocio, tubo.Id, new
        {
            nombre = "Tubo", unidadBase = "m", precio = 12m,
            presentaciones = new[] { new { unidad = "pza", nombre = "Pieza de 6 m", equivalencia = 6m, precio = 70m } },
        });
        var segunda = await caja.GetFromJsonAsync<BajadaConProductos>($"/negocios/{negocio.NegocioId}/caja/bajada?marca={primera!.Marca}");

        Assert.Equal("Pieza de 6 m", Assert.Single(Assert.Single(segunda!.Productos).Presentaciones).Nombre);
    }
}

public sealed record PresentacionRespuesta(Guid Id, string? Nombre, UnidadRespuesta Unidad, decimal Equivalencia, decimal Precio, string? Codigo);

public sealed record UnidadAlmacenRespuesta(string Nombre, string Plural, decimal Equivalencia);

public sealed record ProductoCompleto(
    Guid Id, string Nombre, UnidadRespuesta UnidadBase, decimal? Precio, List<PresentacionRespuesta> Presentaciones,
    UnidadAlmacenRespuesta? UnidadAlmacen, string? Codigo);

public sealed record BajadaConUnidades(List<UnidadRespuesta> Unidades);

public sealed record BajadaConProductos(long Marca, List<ProductoCompleto> Productos);

/// <summary>Ticket 15: Precio al vender.</summary>
public class PrecioAlVenderPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Con_precio_al_vender_el_precio_no_es_obligatorio_y_el_sugerido_es_opcional(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var flete = await api.GuardarProductoCompleto(dueno, negocio, null,
            new { nombre = "Flete", unidadBase = "pza", precioAlVender = true, precioSugerido = 50m });
        var corte = await api.GuardarProductoCompleto(dueno, negocio, null,
            new { nombre = "Corte especial", unidadBase = "pza", precioAlVender = true });

        var bajada = await caja.GetFromJsonAsync<BajadaPrecioAlVender>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal([("Flete", true, 50m), ("Corte especial", true, (decimal?)null)],
            bajada!.Productos.Select(p => (p.Nombre, p.PrecioAlVender, p.PrecioSugerido)));
        Assert.NotEqual(flete.Id, corte.Id);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Sin_precio_al_vender_el_precio_sigue_siendo_obligatorio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var respuesta = await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/productos", new { nombre = "Flete", unidadBase = "pza" });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }
}

public sealed record ProductoPrecioAlVender(string Nombre, bool PrecioAlVender, decimal? PrecioSugerido);

public sealed record BajadaPrecioAlVender(List<ProductoPrecioAlVender> Productos);
