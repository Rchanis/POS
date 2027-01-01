using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace Pos.Pruebas.Api;

public abstract class LlegadaPruebas(IAlmacen almacen) : IDisposable
{
    private static readonly DateTime Ayer = new(2026, 12, 30, 18, 0, 0, DateTimeKind.Utc);

    private readonly Servidor _servidor = new(almacen);

    private record EnCamino(Guid? ViajeId, string Visto, CosaLeida[] Cosas);
    private record CosaLeida(Guid? EncargoId, Guid? ProductoId, string Nombre, decimal Cantidad, decimal? Costo, string Destino);
    private record SinCostoLeido(
        Guid? EntradaId, int? Numero, Guid? EncargoId, Guid? LineaId, string Nombre, decimal Cantidad, string DeQuien, string Fecha);
    private record EntradaLeida(Guid Id, string Fecha, string DeQuien, LineaLeida[] Lineas);
    private record LineaLeida(Guid ProductoId, decimal Cantidad, decimal? Costo);
    private record Hay(Guid ProductoId, decimal Cantidad, decimal? Costo);
    private record EncargoLeido(Guid Id, LineaDeEncargoLeida[] Lineas);
    private record LineaDeEncargoLeida(Guid Id, string Estado, decimal? Costo);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record ProductoLeido(string Nombre, bool PorCompletar);
    private record ListaLeida(Guid? ViajeId, JsonElement[] Lineas);

    [Fact]
    public async Task Un_Viaje_completo_de_la_lista_a_la_tienda()
    {
        var t = await Nuevo();
        var (encargo, silla) = await Encargar(t);
        await Bien(await Marcar(t, new { encargoId = encargo, lineaId = silla, marca = new { estado = "comprado", precio = "300.25" } }));
        await Bien(await Marcar(t, Arroz(t, "48")));

        var visto = await PorLlegar(t);
        Assert.Equal(
            [(t.Arroz, "Arroz 10 lb", 6m, 48m, "existencias"), ((Guid?)null, "Silla", 2m, 300.25m, "apartado")],
            visto.Cosas.Select(c => (c.ProductoId, c.Nombre, c.Cantidad, c.Costo!.Value, c.Destino)));
        await Bien(await Llego(t, visto));
        await Bien(await Llego(t, visto));

        var entrada = Assert.Single(await Leer<EntradaLeida[]>(t.Dueno, "entradas"));
        Assert.Equal((visto.ViajeId, "2026-12-31", "PriceSmart socio"), (entrada.Id, entrada.Fecha, entrada.DeQuien));
        Assert.Equal([new(t.Arroz, 6m, 48m)], entrada.Lineas);
        Assert.Equal([new(t.Arroz, 6m, 48m)], await Leer<Hay[]>(t.Dueno, "existencias"));
        Assert.Equal(new LineaDeEncargoLeida(silla, "tienda", 300.25m), await Linea(t.Dueno));
        // El Cajero ve que llegó y nunca lo que costó.
        Assert.Equal(new LineaDeEncargoLeida(silla, "tienda", null), await Linea(t.Cajero));
        Assert.DoesNotContain("300.25", await t.Cajero.GetStringAsync("encargos"));

        var siguiente = await Leer<ListaLeida>(t.Dueno, "lista-de-compras");
        Assert.NotEqual(visto.ViajeId, Assert.NotNull(siguiente.ViajeId));
        Assert.Empty(siguiente.Lineas);
        Assert.Empty((await PorLlegar(t)).Cosas);
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false }));
    }

    [Fact]
    public async Task Lo_que_llego_sin_costo_se_completa_aunque_Compras_ya_este_apagada()
    {
        var t = await Nuevo();
        var (encargo, silla) = await Encargar(t);
        await Bien(await Marcar(t, new { encargoId = encargo, lineaId = silla, marca = new { estado = "comprado" } }));
        await Bien(await Marcar(t, Arroz(t, null)));
        var visto = await PorLlegar(t);
        await Bien(await Llego(t, visto));
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false }));

        var viaje = visto.ViajeId!.Value;
        Assert.Equal(
            [
                new(viaje, 1, null, null, "Arroz 10 lb", 6m, "PriceSmart socio", "2026-12-31"),
                new(null, null, encargo, silla, "Silla", 2m, "", "2026-12-31"),
            ],
            (await Leer<SinCostoLeido[]>(t.Dueno, "entradas/sin-costo")).OrderBy(l => l.Nombre));
        Assert.Null(Assert.Single(Assert.Single(await Leer<EntradaLeida[]>(t.Dueno, "entradas")).Lineas).Costo);
        Assert.Null(Assert.Single(await Leer<Hay[]>(t.Dueno, "existencias")).Costo);

        foreach (var malo in new[] { "0", "-1", "1.005" })
            await Rechazada("datos_invalidos", await Completar(t.Dueno, $"entradas/{viaje}/lineas/1", malo), HttpStatusCode.BadRequest);
        await Bien(await Completar(t.Dueno, $"entradas/{viaje}/lineas/1", "48.50"));
        await Bien(await Completar(t.Dueno, $"entradas/{viaje}/lineas/1", "48.5"));
        await Rechazada("ya_tiene_costo", await Completar(t.Dueno, $"entradas/{viaje}/lineas/1", "49"));
        await Rechazada("sin_costo_desconocido", await Completar(t.Dueno, $"entradas/{viaje}/lineas/2", "49"), HttpStatusCode.NotFound);
        await Bien(await Completar(t.Dueno, $"encargos/{encargo}/lineas/{silla}", "300.25"));

        Assert.Empty(await Leer<SinCostoLeido[]>(t.Dueno, "entradas/sin-costo"));
        Assert.Equal([new(t.Arroz, 6m, 48.50m)], await Leer<Hay[]>(t.Dueno, "existencias"));
        Assert.Equal(300.25m, (await Linea(t.Dueno)).Costo);
        Assert.Null((await Linea(t.Cajero)).Costo);
    }

    [Fact]
    public async Task Si_cambio_lo_que_se_vio_lo_dice_y_no_cierra()
    {
        var t = await Nuevo();
        await Rechazada("viaje_desconocido", await Llego(t, new(Guid.NewGuid(), "x", [])), HttpStatusCode.NotFound);
        Assert.Null((await PorLlegar(t)).ViajeId);
        await Bien(await Marcar(t, Arroz(t, null)));
        var visto = await PorLlegar(t);

        await Bien(await Marcar(t, Arroz(t, "48")));

        await Rechazada("viaje_cambio", await Llego(t, visto));
        await Rechazada("fecha_futura", await Llego(t, await PorLlegar(t), $"{DateTime.UtcNow.AddDays(2):yyyy-MM-dd}"), HttpStatusCode.BadRequest);
        Assert.Empty(await Leer<Hay[]>(t.Dueno, "existencias"));
        await Bien(await Llego(t, await PorLlegar(t)));
        await Rechazada("viaje_ya_cerrado", await Llego(t, visto));
        await Rechazada("nada_en_camino", await Llego(t, await PorLlegar(t)));
    }

    [Fact]
    public async Task Lo_de_un_Viaje_cerrado_que_sube_tarde_no_se_pierde_en_silencio()
    {
        var t = await Nuevo();
        await Bien(await Marcar(t, Arroz(t, null)));
        var visto = await PorLlegar(t);
        await Bien(await Llego(t, visto));
        var (encargo, silla) = await Encargar(t);

        Assert.Equal("viaje_cerrado", await Subir(t, new
        {
            en = Ayer,
            viajeId = visto.ViajeId,
            encargoId = encargo,
            lineaId = silla,
            marca = new { estado = "comprado" },
        }));
        Assert.Equal("ya_entro", await Subir(t, Arroz(t, "48", visto.ViajeId)));
        Assert.Null(await Subir(t, Arroz(t, null, visto.ViajeId)));
        await Rechazada("ya_entro", await Marcar(t, Arroz(t, "48", visto.ViajeId)));
        await Bien(await Marcar(t, Arroz(t, null, visto.ViajeId)));

        Assert.Empty((await PorLlegar(t)).Cosas);
        Assert.Equal(6m, Assert.Single(await Leer<Hay[]>(t.Dueno, "existencias")).Cantidad);
    }

    [Fact]
    public async Task Repetir_una_marca_ya_aplicada_cuando_el_Viaje_ya_se_cerro_contesta_bien()
    {
        var t = await Nuevo();
        var (ruta, marca) = ($"lista-de-compras/cambios/{Guid.NewGuid()}", Arroz(t, "48"));
        await Bien(await t.Dueno.PutAsJsonAsync(ruta, marca));
        await Bien(await Llego(t, await PorLlegar(t)));

        await Bien(await t.Dueno.PutAsJsonAsync(ruta, marca));

        Assert.Empty((await PorLlegar(t)).Cosas);
    }

    [Fact]
    public async Task Lo_cancelado_que_no_era_Producto_sale_en_el_catalogo_por_completar()
    {
        var t = await Nuevo();
        var (encargo, linea) = (Guid.NewGuid(), Guid.NewGuid());
        var duena = (await _servidor.Repositorio.Usuarios()).First(u => u.NegocioId == t.Id);
        await _servidor.Repositorio.CrearEncargo(new(t.Id, encargo, t.Cliente, null, duena.Id, Ayer,
            [new(linea, null, "Silla", 2m, 342m, null, null, null, EstadoDeLinea.Cancelado)]), false);
        await Bien(await Marcar(t, new { encargoId = encargo, lineaId = linea, marca = new { estado = "comprado", precio = "300" } }));

        await Bien(await Llego(t, await PorLlegar(t)));

        Assert.Equal([new("Arroz 10 lb", false), new("Silla", true)], await Leer<ProductoLeido[]>(t.Cajero, "productos"));
        Assert.Equal(2m, Assert.Single(await Leer<Hay[]>(t.Dueno, "existencias")).Cantidad);
    }

    [Fact]
    public async Task Es_solo_del_Dueno_y_la_llegada_pide_Compras_encendida()
    {
        var t = await Nuevo();
        await Bien(await Marcar(t, Arroz(t, null)));
        var visto = await PorLlegar(t);
        var llego = new { visto = visto.Visto, fecha = "2026-12-31" };

        foreach (var ruta in new[] { "viaje/por-llegar", "entradas/sin-costo" })
            await Rechazada("solo_dueno", await t.Cajero.GetAsync(ruta), HttpStatusCode.Forbidden);
        await Rechazada("solo_dueno", await t.Cajero.PutAsJsonAsync($"viajes/{visto.ViajeId}/llego", llego), HttpStatusCode.Forbidden);
        await Rechazada("solo_dueno", await Completar(t.Cajero, $"entradas/{visto.ViajeId}/lineas/1", "1"), HttpStatusCode.Forbidden);
        await Rechazada("solo_dueno", await Completar(t.Cajero, $"encargos/{Guid.NewGuid()}/lineas/{Guid.NewGuid()}", "1"), HttpStatusCode.Forbidden);
        Assert.Single((await PorLlegar(t)).Cosas);

        await Bien(await Llego(t, visto));
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false }));
        await Rechazada("funcion_apagada", await t.Dueno.GetAsync("viaje/por-llegar"));
        await Rechazada("funcion_apagada", await t.Dueno.PutAsJsonAsync($"viajes/{Guid.NewGuid()}/llego", llego));
    }

    public void Dispose() => _servidor.Dispose();

    private record Tienda(Guid Id, HttpClient Dueno, HttpClient Cajero, Guid Arroz, Guid Cliente, Guid Socio);

    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        foreach (var funcion in new[] { "encargos", "compras" })
            await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion, encendida = true }));
        var (arroz, cliente, socio) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await _servidor.Repositorio.CrearProducto(new(id, arroz, "Arroz 10 lb", 58m));
        await _servidor.Repositorio.CrearCliente(new(id, cliente, "Marta", "5555-0101"), false);
        await _servidor.Repositorio.GuardarProveedor(new(id, socio, "PriceSmart socio", "", ""));
        return new(id, dueno, cajero, arroz, cliente, socio);
    }

    /// <summary>Dos sillas, que no son un Producto.</summary>
    private static async Task<(Guid Encargo, Guid Linea)> Encargar(Tienda t)
    {
        var (encargo, linea) = (Guid.NewGuid(), Guid.NewGuid());
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{encargo}", new
        {
            clienteId = t.Cliente,
            anotadoEn = Ayer,
            lineas = new[] { new { id = linea, descripcion = "Silla", cantidad = "2", precio = "342" } },
        }));
        return (encargo, linea);
    }

    /// <summary>Seis de arroz compradas para la tienda.</summary>
    private static object Arroz(Tienda t, string? precio, Guid? viajeId = null) => new
    {
        en = Ayer,
        viajeId,
        productoId = t.Arroz,
        marca = new { estado = "comprado", cantidad = "6", proveedorId = t.Socio, precio },
    };

    private static Task<HttpResponseMessage> Marcar(Tienda t, object cambio)
    {
        var datos = JsonSerializer.SerializeToNode(cambio)!.AsObject();
        datos.TryAdd("en", Ayer);
        return t.Dueno.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}", datos);
    }

    private static async Task<string?> Subir(Tienda t, object datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(await t.Dueno.PostAsJsonAsync(
            "cola", new[] { new { id = Guid.NewGuid(), tipo = "lista_de_compras", datos } }))).Rechazo;

    private static Task<EnCamino> PorLlegar(Tienda t) => Leer<EnCamino>(t.Dueno, "viaje/por-llegar");

    private static Task<HttpResponseMessage> Llego(Tienda t, EnCamino visto, string fecha = "2026-12-31") =>
        t.Dueno.PutAsJsonAsync($"viajes/{visto.ViajeId}/llego", new { visto = visto.Visto, fecha });

    private static Task<HttpResponseMessage> Completar(HttpClient usuario, string linea, string costo) =>
        usuario.PutAsJsonAsync($"{linea}/costo", new { costo });

    private static async Task<LineaDeEncargoLeida> Linea(HttpClient usuario) =>
        Assert.Single(Assert.Single(await Leer<EncargoLeido[]>(usuario, "encargos")).Lineas);

    /// <summary>Los decimales vienen como texto.</summary>
    private static async Task<T> Leer<T>(HttpClient usuario, string ruta) =>
        (await Servidor.Leer<JsonElement>(await usuario.GetAsync(ruta))).Deserialize<T>(FormatoJson.Opciones)!;

    private static async Task Rechazada(
        string codigo, HttpResponseMessage respuesta, HttpStatusCode estado = HttpStatusCode.Conflict) =>
        Assert.Equal((estado, codigo), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, $"{respuesta.StatusCode}: {await respuesta.Content.ReadAsStringAsync()}");
}

public class LlegadaEnMemoria(EnMemoria almacen) : LlegadaPruebas(almacen), IClassFixture<EnMemoria>;

public class LlegadaEnPostgres(EnPostgres almacen) : LlegadaPruebas(almacen), IClassFixture<EnPostgres>;
