using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace Pos.Pruebas.Api;

public abstract class EntradasPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record Linea(Guid ProductoId, decimal Cantidad, decimal Costo);
    private record Leida(Guid Id, string Fecha, string DeQuien, string Nota, Linea[] Lineas);
    private record Hay(Guid ProductoId, decimal Cantidad, decimal Costo);
    private record DeProducto(Guid ProveedorId, bool Habitual, decimal? UltimoPrecio, string? UltimoPrecioFecha);

    [Fact]
    public async Task Con_Compras_apagada_guarda_el_texto_libre()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);

        var guardada = await Leer<Leida>(await Registrar(dueno, arroz, 12m, 48.50m, deQuien: " Don Chepe "));

        Assert.Equal("Don Chepe", guardada.DeQuien);
        Assert.Equal(new Linea(arroz, 12m, 48.50m), Assert.Single(guardada.Lineas));
        Assert.Equal([new(arroz, 12m, 48.50m)], await Leer<Hay[]>(await dueno.GetAsync("existencias")));
        Assert.Equal(guardada.Id, Assert.Single(await Leer<Leida[]>(await dueno.GetAsync("entradas"))).Id);
    }

    [Fact]
    public async Task Con_Compras_apagada_no_acepta_un_Proveedor()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);

        await Rechazada("funcion_apagada", await Registrar(dueno, arroz, 1m, 1m, proveedorId: Guid.NewGuid()));

        Assert.Empty(await Leer<Hay[]>(await dueno.GetAsync("existencias")));
    }

    [Fact]
    public async Task Con_Compras_encendida_elige_Proveedor_y_actualiza_su_ultimo_precio()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);
        await Compras(dueno, true);
        var (empresas, socio) = (await CrearProveedor(dueno, "PriceSmart empresas"), await CrearProveedor(dueno, "PriceSmart socio"));

        await Rechazada("elija_proveedor", await Registrar(dueno, arroz, 1m, 64m, deQuien: "PriceSmart"));
        var guardada = await Leer<Leida>(await Registrar(dueno, arroz, 1m, 64m, "2026-12-28", proveedorId: empresas));
        await Leer<Leida>(await Registrar(dueno, arroz, 1m, 66.95m, "2026-12-28", proveedorId: socio));
        await Leer<Leida>(await Registrar(dueno, arroz, 1m, 50m, "2026-12-01", proveedorId: socio));

        Assert.Equal("PriceSmart empresas", guardada.DeQuien);
        Assert.Equal([new(empresas, true, 64m, "2026-12-28"), new(socio, false, 66.95m, "2026-12-28")], await Precios(dueno));

        await Compras(dueno, false);
        await Leer<Leida>(await Registrar(dueno, arroz, 1m, 70m, deQuien: "Don Chepe"));
        await Compras(dueno, true);
        Assert.Equal([new(empresas, true, 64m, "2026-12-28"), new(socio, false, 66.95m, "2026-12-28")], await Precios(dueno));
    }

    [Fact]
    public async Task Con_Compras_encendida_el_Proveedor_es_opcional()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        await Compras(dueno, true);

        var guardada = await Leer<Leida>(await Registrar(dueno, await CrearProducto(negocio), 1m, 64m));

        Assert.Equal("", guardada.DeQuien);
        Assert.Empty(await Precios(dueno));
    }

    [Fact]
    public async Task Repetirla_suma_una_sola_vez_aunque_Compras_ya_este_apagada()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);
        await Compras(dueno, true);
        var mayoreo = await CrearProveedor(dueno, "Mayoreo");
        var id = Guid.NewGuid();

        await Leer<Leida>(await Registrar(dueno, arroz, 2m, 10m, proveedorId: mayoreo, id: id));
        await Compras(dueno, false);
        var otraVez = await Leer<Leida>(await Registrar(dueno, arroz, 2.000m, 10.00m, proveedorId: mayoreo, id: id));

        Assert.Equal(id, otraVez.Id);
        Assert.Equal([new(arroz, 2m, 10m)], await Leer<Hay[]>(await dueno.GetAsync("existencias")));
    }

    [Fact]
    public async Task El_mismo_id_con_otros_datos_se_rechaza_en_vez_de_perderlos_en_silencio()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);
        var id = Guid.NewGuid();
        await Leer<Leida>(await Registrar(dueno, arroz, 2m, 10m, id: id));

        await Rechazada("entrada_ya_guardada", await Registrar(dueno, arroz, 3m, 10m, id: id));

        Assert.Equal([new(arroz, 2m, 10m)], await Leer<Hay[]>(await dueno.GetAsync("existencias")));
    }

    [Theory]
    [InlineData("0", "1")]
    [InlineData("-1", "1")]
    [InlineData("1.2345", "1")]
    [InlineData("10000000000", "1")]
    [InlineData("1", "0")]
    [InlineData("1", "1.005")]
    [InlineData("1", "10000000000")]
    public async Task Rechaza_una_Cantidad_o_un_Costo_que_no_sirve(string cantidad, string costo)
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);

        await Rechazada("entrada_invalida", await dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-28",
            deQuien = "",
            nota = "",
            proveedorId = (Guid?)null,
            lineas = new[] { new { productoId = arroz, cantidad, costo } },
        }), HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task Rechaza_una_Entrada_vacia_o_con_fecha_futura()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);

        await Rechazada("entrada_invalida", await dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-28",
            deQuien = "",
            nota = "",
            proveedorId = (Guid?)null,
            lineas = Array.Empty<object>(),
        }), HttpStatusCode.BadRequest);
        await Rechazada("entrada_invalida", await dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-28",
            deQuien = "",
            nota = "",
            proveedorId = (Guid?)null,
            lineas = new object?[] { null },
        }), HttpStatusCode.BadRequest);
        await Rechazada("fecha_futura", await Registrar(dueno, arroz, 1m, 1m,
            DateTime.UtcNow.AddDays(2).ToString("yyyy-MM-dd")), HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task No_acepta_un_Producto_ni_un_Proveedor_de_otro_Negocio()
    {
        var (negocio, dueno, _) = await _servidor.NuevoNegocio();
        var (otro, otroDueno, _) = await _servidor.NuevoNegocio();
        var (mio, ajeno) = (await CrearProducto(negocio), await CrearProducto(otro));
        await Compras(dueno, true);
        await Compras(otroDueno, true);
        var proveedorAjeno = await CrearProveedor(otroDueno, "Mayoreo");

        await Rechazada("producto_desconocido", await Registrar(dueno, ajeno, 1m, 1m), HttpStatusCode.NotFound);
        await Rechazada("proveedor_desconocido",
            await Registrar(dueno, mio, 1m, 1m, proveedorId: proveedorAjeno), HttpStatusCode.NotFound);

        Assert.Empty(await Leer<Leida[]>(await dueno.GetAsync("entradas")));
    }

    [Fact]
    public async Task El_Cajero_no_recibe_precios_de_compra_por_ninguna_ruta()
    {
        var (negocio, dueno, cajero) = await _servidor.NuevoNegocio();
        var arroz = await CrearProducto(negocio);
        await Compras(dueno, true);
        var mayoreo = await CrearProveedor(dueno, "Mayoreo");
        await Leer<Leida>(await Registrar(dueno, arroz, 1m, 43.21m, proveedorId: mayoreo));

        foreach (var ruta in new[] { "entradas", "existencias", "proveedores", "productos/proveedores" })
            await Rechazada("solo_dueno", await cajero.GetAsync(ruta), HttpStatusCode.Forbidden);
        await Rechazada("solo_dueno", await Registrar(cajero, arroz, 1m, 1m), HttpStatusCode.Forbidden);
        foreach (var ruta in new[] { "configuracion", "productos" })
        {
            var respuesta = await cajero.GetAsync(ruta);
            Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
            var texto = await respuesta.Content.ReadAsStringAsync();
            Assert.DoesNotContain("43.21", texto);
            Assert.DoesNotContain("Mayoreo", texto);
        }
    }

    public void Dispose() => _servidor.Dispose();

    private static Task<HttpResponseMessage> Registrar(HttpClient usuario, Guid producto, decimal cantidad, decimal costo,
        string fecha = "2026-12-28", string deQuien = "", Guid? proveedorId = null, Guid? id = null) =>
        usuario.PostAsJsonAsync("entradas", new
        {
            id = id ?? Guid.NewGuid(),
            fecha,
            deQuien,
            nota = "",
            proveedorId,
            lineas = new[] { new { productoId = producto, cantidad = $"{cantidad}", costo = $"{costo}" } },
        });

    private static async Task<DeProducto[]> Precios(HttpClient dueno) =>
        [.. (await Leer<DeProducto[]>(await dueno.GetAsync("productos/proveedores"))).OrderByDescending(p => p.Habitual)];

    private async Task<Guid> CrearProducto(Guid negocio)
    {
        var producto = new Producto(negocio, Guid.NewGuid(), "Arroz 10 lb", 58m);
        await _servidor.Repositorio.CrearProducto(producto);
        return producto.Id;
    }

    private static async Task<Guid> CrearProveedor(HttpClient dueno, string nombre)
    {
        var id = Guid.NewGuid();
        (await dueno.PutAsJsonAsync($"proveedores/{id}", new { nombre, telefono = "", nota = "" })).EnsureSuccessStatusCode();
        return id;
    }

    private static async Task Compras(HttpClient dueno, bool encendida) =>
        (await dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida })).EnsureSuccessStatusCode();

    /// <summary>Los decimales vienen como texto.</summary>
    private static async Task<T> Leer<T>(HttpResponseMessage respuesta) =>
        (await Servidor.Leer<JsonElement>(respuesta)).Deserialize<T>(FormatoJson.Opciones)!;

    private static async Task Rechazada(
        string codigo, HttpResponseMessage respuesta, HttpStatusCode estado = HttpStatusCode.Conflict)
    {
        Assert.Equal(estado, respuesta.StatusCode);
        Assert.Equal(codigo, await Servidor.Codigo(respuesta));
    }
}

public class EntradasEnMemoria(EnMemoria almacen) : EntradasPruebas(almacen), IClassFixture<EnMemoria>;

public class EntradasEnPostgres(EnPostgres almacen) : EntradasPruebas(almacen), IClassFixture<EnPostgres>;
