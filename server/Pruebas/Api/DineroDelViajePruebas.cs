using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace Pos.Pruebas.Api;

public abstract class DineroDelViajePruebas(IAlmacen almacen) : IDisposable
{
    private static readonly DateTime Ayer = new(2026, 12, 30, 18, 0, 0, DateTimeKind.Utc);

    private readonly Servidor _servidor = new(almacen);

    private record ListaLeida(Guid? ViajeId, DineroLeido Dinero);
    private record DineroLeido(SalidaLeida[] Salidas, GastoLeido[] Gastos);
    private record SalidaLeida(Guid Id, decimal Monto, DateTime En);
    private record GastoLeido(Guid Id, string Motivo, decimal Monto, DateTime En);
    private record ViajeLeido(Guid Id, string LlegoEl, CosaLeida[] Cosas, DineroLeido Dinero);
    private record CosaLeida(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, string Nombre, bool ParaLaTienda, decimal Cantidad, decimal? Costo,
        decimal? PrecioDeVenta, decimal? PrecioAnterior, string? Referencia);
    private record EnCamino(Guid? ViajeId, string Visto);
    private record Hay(Guid ProductoId, decimal Cantidad, decimal? Costo);
    private record RespuestaDeCola(Guid Id, string? Rechazo);

    [Fact]
    public async Task El_efectivo_y_los_gastos_se_ven_en_el_Viaje_abierto_y_despues_en_el_historial()
    {
        var t = await Nuevo();
        var (salida, gasolina, comida) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        // Antes de comprar nada, y repetidos.
        foreach (var _ in new int[2])
        {
            Assert.Null(await Cola(t.Dueno, salida, "salida_de_efectivo", t.Salida("500.25")));
            Assert.Null(await Cola(t.Dueno, gasolina, "gasto", Gasto("150")));
        }
        await Bien(await t.Dueno.PutAsJsonAsync($"gastos/{comida}", Gasto("60.5", " Comida ")));
        var antes = await Leer<ListaLeida>(t.Dueno, "lista-de-compras");
        Assert.Equal([new(salida, 500.25m, Ayer)], antes.Dinero.Salidas);
        Assert.Equal([new(gasolina, "Gasolina", 150m, Ayer), new(comida, "Comida", 60.5m, Ayer)],
            antes.Dinero.Gastos.OrderByDescending(g => g.Monto));

        await Comprar(t, antes.ViajeId, "48");
        Assert.Empty(await Leer<ViajeLeido[]>(t.Dueno, "viajes"));
        await Llego(t);
        // Ya cerrado: un gasto que faltaba anotar y otro que no era.
        await Bien(await t.Dueno.DeleteAsync($"gastos/{comida}"));
        await Bien(await t.Dueno.PutAsJsonAsync($"gastos/{Guid.NewGuid()}", Gasto("25", "Parqueo", antes.ViajeId)));
        Assert.Null(await Cola(t.Dueno, Guid.NewGuid(), "salida_de_efectivo", t.Salida("20", antes.ViajeId)));

        var viaje = Assert.Single(await Leer<ViajeLeido[]>(t.Dueno, "viajes"));
        Assert.Equal((antes.ViajeId, "2026-12-31"), (viaje.Id, viaje.LlegoEl));
        Assert.Equal([new(null, null, t.Arroz, "Arroz 10 lb", true, 6m, 48m, 58m, null, null)], viaje.Cosas);
        Assert.Equal([20m, 500.25m], viaje.Dinero.Salidas.Select(s => s.Monto).Order());
        Assert.Equal([("Gasolina", 150m), ("Parqueo", 25m)],
            viaje.Dinero.Gastos.Select(g => (g.Motivo, g.Monto)).Order());
        var siguiente = await Leer<ListaLeida>(t.Dueno, "lista-de-compras");
        Assert.Empty(siguiente.Dinero.Salidas);
        Assert.Empty(siguiente.Dinero.Gastos);
        // Ni los gastos ni el efectivo cambian lo que costó cada cosa.
        Assert.Equal([new(t.Arroz, 6m, 48m)], await Leer<Hay[]>(t.Dueno, "existencias"));
    }

    [Fact]
    public async Task Un_Viaje_cerrado_solo_cambia_si_se_completa_un_precio_que_faltaba()
    {
        var t = await Nuevo();
        await Comprar(t, null, null);
        await Llego(t);
        Assert.Null(Assert.Single(Assert.Single(await Leer<ViajeLeido[]>(t.Dueno, "viajes")).Cosas).Costo);

        var viaje = Assert.Single(await Leer<ViajeLeido[]>(t.Dueno, "viajes")).Id;
        await Bien(await t.Dueno.PutAsJsonAsync($"entradas/{viaje}/lineas/1/costo", new { costo = "47" }));

        Assert.Equal(47m, Assert.Single(Assert.Single(await Leer<ViajeLeido[]>(t.Dueno, "viajes")).Cosas).Costo);
    }

    [Fact]
    public async Task El_dinero_que_ya_salio_se_guarda_aunque_el_Turno_se_cortara_o_Compras_se_apagara()
    {
        var t = await Nuevo();
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false }));
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "corte",
            new { turnoId = t.Turno, cortadoEn = Ayer, esperado = "-300", contado = "0" }));
        var gasto = Guid.NewGuid();

        Assert.Null(await Cola(t.Dueno, Guid.NewGuid(), "salida_de_efectivo", t.Salida("500")));
        Assert.Null(await Cola(t.Dueno, gasto, "gasto", Gasto("150")));
        foreach (var respuesta in new[]
                 {
                     await t.Dueno.GetAsync("viajes"), await t.Dueno.DeleteAsync($"gastos/{gasto}"),
                     await t.Dueno.PutAsJsonAsync($"gastos/{Guid.NewGuid()}", Gasto("1")),
                 })
            await Rechazada("funcion_apagada", respuesta);

        // Apagada no borra nada.
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = true }));
        var dinero = (await Leer<ListaLeida>(t.Dueno, "lista-de-compras")).Dinero;
        Assert.Equal(500m, Assert.Single(dinero.Salidas).Monto);
        Assert.Equal(150m, Assert.Single(dinero.Gastos).Monto);
    }

    [Fact]
    public async Task Solo_lo_ve_y_lo_hace_el_Dueno()
    {
        var t = await Nuevo();
        var gasto = Guid.NewGuid();
        await Bien(await t.Dueno.PutAsJsonAsync($"gastos/{gasto}", Gasto("150")));

        foreach (var respuesta in new[]
                 {
                     await t.Cajero.GetAsync("viajes"), await t.Cajero.DeleteAsync($"gastos/{gasto}"),
                     await t.Cajero.PutAsJsonAsync($"gastos/{Guid.NewGuid()}", Gasto("1")),
                 })
            await Rechazada("solo_dueno", respuesta, HttpStatusCode.Forbidden);
        Assert.Equal("solo_dueno", await Cola(t.Cajero, Guid.NewGuid(), "gasto", Gasto("1")));
        Assert.Equal("solo_dueno", await Cola(t.Cajero, Guid.NewGuid(), "salida_de_efectivo", t.Salida("1")));

        var dinero = (await Leer<ListaLeida>(t.Dueno, "lista-de-compras")).Dinero;
        Assert.Empty(dinero.Salidas);
        Assert.Equal(gasto, Assert.Single(dinero.Gastos).Id);
    }

    [Fact]
    public async Task Pide_montos_en_centavos_un_motivo_y_lo_que_sea_de_este_Negocio()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());
        var gasto = Guid.NewGuid();
        await Bien(await t.Dueno.PutAsJsonAsync($"gastos/{gasto}", Gasto("150")));
        var viaje = (await Leer<ListaLeida>(t.Dueno, "lista-de-compras")).ViajeId;

        foreach (var malo in new[] { "0", "-5", "1.005", "1000000000" })
        {
            Assert.Equal("datos_invalidos", await Cola(t.Dueno, Guid.NewGuid(), "salida_de_efectivo", t.Salida(malo)));
            await Rechazada("datos_invalidos",
                await t.Dueno.PutAsJsonAsync($"gastos/{Guid.NewGuid()}", Gasto(malo)), HttpStatusCode.BadRequest);
        }
        foreach (var motivo in new[] { null, " ", new string('a', 101) })
            Assert.Equal("datos_invalidos", await Cola(t.Dueno, Guid.NewGuid(), "gasto", Gasto("1", motivo)));

        Assert.Equal("turno_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "salida_de_efectivo", t.Salida("1")));
        Assert.Equal("viaje_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "salida_de_efectivo", otro.Salida("1", viaje)));
        Assert.Equal("viaje_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "gasto", Gasto("1", "x", viaje)));
        await Rechazada("gasto_desconocido", await otro.Dueno.DeleteAsync($"gastos/{gasto}"), HttpStatusCode.NotFound);
        Assert.Equal([gasto], (await Leer<ListaLeida>(t.Dueno, "lista-de-compras")).Dinero.Gastos.Select(g => g.Id));
    }

    public void Dispose() => _servidor.Dispose();

    private record Tienda(Guid Id, HttpClient Dueno, HttpClient Cajero, Guid Arroz, Guid Turno)
    {
        public object Salida(string monto, Guid? viajeId = null) => new { turnoId = Turno, viajeId, monto, en = Ayer };
    }

    /// <summary>Con Compras encendida y un Turno abierto en su Caja.</summary>
    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = true }));
        var t = new Tienda(id, dueno, cajero, Guid.NewGuid(), Guid.NewGuid());
        await _servidor.Repositorio.CrearProducto(new(id, t.Arroz, "Arroz 10 lb", 58m));
        var caja = Guid.NewGuid();
        await Bien(await dueno.PutAsync($"cajas/{caja}", null));
        Assert.Null(await Cola(cajero, t.Turno, "turno", new { cajaId = caja, abiertoEn = Ayer, fondoInicial = "200" }));
        return t;
    }

    private static object Gasto(string monto, string? motivo = "Gasolina", Guid? viajeId = null) =>
        new { viajeId, motivo, monto, en = Ayer };

    private static async Task Comprar(Tienda t, Guid? viajeId, string? precio) =>
        await Bien(await t.Dueno.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}", new
        {
            en = Ayer,
            viajeId,
            productoId = t.Arroz,
            marca = new { estado = "comprado", cantidad = "6", precio },
        }));

    private static async Task Llego(Tienda t)
    {
        var visto = await Leer<EnCamino>(t.Dueno, "viaje/por-llegar");
        await Bien(await t.Dueno.PutAsJsonAsync($"viajes/{visto.ViajeId}/llego", new { visto = visto.Visto, fecha = "2026-12-31" }));
    }

    private static async Task<string?> Cola(HttpClient usuario, Guid id, string tipo, object datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo, datos } }))).Rechazo;

    private static async Task<T> Leer<T>(HttpClient usuario, string ruta) =>
        (await Servidor.Leer<JsonElement>(await usuario.GetAsync(ruta))).Deserialize<T>(FormatoJson.Opciones)!;

    private static async Task Rechazada(
        string codigo, HttpResponseMessage respuesta, HttpStatusCode estado = HttpStatusCode.Conflict) =>
        Assert.Equal((estado, codigo), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, $"{respuesta.StatusCode}: {await respuesta.Content.ReadAsStringAsync()}");
}

public class DineroDelViajeEnMemoria(EnMemoria almacen) : DineroDelViajePruebas(almacen), IClassFixture<EnMemoria>;

public class DineroDelViajeEnPostgres(EnPostgres almacen) : DineroDelViajePruebas(almacen), IClassFixture<EnPostgres>;
