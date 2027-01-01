using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

public abstract class PreciosConfirmadosPruebas(IAlmacen almacen) : IDisposable
{
    private const string Direccion = "https://ejemplo.com/p/{codigo}", ElPrecio = "4321.09";

    private readonly Servidor _servidor = new(almacen);

    private record Lista(Confirmado[] Confirmados, ProveedorLeido[] Proveedores);
    private record Confirmado(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, Guid ProveedorId, string Precio, DateTimeOffset En, DateTimeOffset? Hasta);
    private record ProveedorLeido(Guid Id, string? Busqueda);

    [Fact]
    public async Task El_Dueno_confirma_lo_de_un_Producto_y_lo_de_un_Encargo_y_lo_baja_con_la_lista()
    {
        var t = await Nuevo();
        var antes = DateTimeOffset.UtcNow.AddSeconds(-1);

        var arroz = await Servidor.Leer<Confirmado>(await DelArroz(t.Dueno, t, "42.10"));
        var silla = await Servidor.Leer<Confirmado>(await DeLaSilla(t.Dueno, t, "300"));

        Assert.Equal((t.Arroz, null, t.Socio, "42.10"), (arroz.ProductoId, arroz.EncargoId, arroz.ProveedorId, arroz.Precio));
        Assert.Equal((null, t.Encargo, t.Silla), (silla.ProductoId, silla.EncargoId, silla.LineaId));
        Assert.InRange(arroz.En, antes, DateTimeOffset.UtcNow);
        var lista = await LeerLista(t);
        Assert.Equal(["42.10", "300.00"], lista.Confirmados.Select(c => decimal.Parse(c.Precio).ToString("0.00")));
        Assert.All(lista.Confirmados, c => Assert.Null(c.Hasta));
        Assert.Equal(t.UsuarioId, (await _servidor.Repositorio.PreciosConfirmados(t.Id))[0].UsuarioId);
    }

    [Theory]
    [InlineData("0")]
    [InlineData("-1")]
    [InlineData("1.005")]
    [InlineData("1000000000000")]
    public async Task No_acepta_un_precio_que_no_es(string precio)
    {
        var t = await Nuevo();

        Assert.Equal("datos_invalidos", await Servidor.Codigo(await DelArroz(t.Dueno, t, precio)));
        Assert.Equal("datos_invalidos", await Servidor.Codigo(await DeLaSilla(t.Dueno, t, precio)));
        Assert.Empty((await LeerLista(t)).Confirmados);
    }

    [Fact]
    public async Task No_acepta_algo_de_otro_Negocio()
    {
        var (t, otra) = (await Nuevo(), await Nuevo());

        foreach (var (respuesta, codigo) in new[]
                 {
                     (await DelArroz(t.Dueno, t with { Arroz = otra.Arroz }, "1"), "producto_desconocido"),
                     (await DelArroz(t.Dueno, t with { Socio = otra.Socio }, "1"), "proveedor_desconocido"),
                     (await DeLaSilla(t.Dueno, t with { Socio = otra.Socio }, "1"), "proveedor_desconocido"),
                     (await DeLaSilla(otra.Dueno, t with { Socio = otra.Socio }, "1"), "linea_desconocida"),
                 })
            Assert.Equal(codigo, await Servidor.Codigo(respuesta));
    }

    [Fact]
    public async Task Despues_de_una_Entrada_ya_no_baja_salvo_para_lo_que_se_compro_antes_de_ella()
    {
        var t = await Nuevo();
        await Bien(await DelArroz(t.Dueno, t, "42"));
        await Bien(await DeLaSilla(t.Dueno, t, "300"));
        await Bien(await t.Dueno.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}", new
        {
            en = DateTimeOffset.UtcNow,
            productoId = t.Arroz,
            marca = new { estado = "comprado", cantidad = "1", proveedorId = t.Socio, precio = "44" },
        }));
        Assert.Equal(2, (await LeerLista(t)).Confirmados.Length);

        await Entrar(t);
        var confirmados = (await LeerLista(t)).Confirmados;
        Assert.Equal([true, false], confirmados.Select(c => c.Hasta is not null));

        await Bien(await t.Dueno.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}",
            new { en = DateTimeOffset.UtcNow, productoId = t.Arroz, marca = new { estado = "porComprar" } }));
        Assert.Equal(t.Silla, Assert.Single((await LeerLista(t)).Confirmados).LineaId);
    }

    [Fact]
    public async Task La_direccion_de_busqueda_se_guarda_se_cambia_y_se_quita()
    {
        var t = await Nuevo();
        Assert.Null(Assert.Single((await LeerLista(t)).Proveedores).Busqueda);

        await Bien(await GuardarSocio(t, $" {Direccion} "));
        Assert.Equal(Direccion, Assert.Single((await LeerLista(t)).Proveedores).Busqueda);
        await Bien(await GuardarSocio(t, null));
        Assert.Equal(Direccion, Assert.Single((await LeerLista(t)).Proveedores).Busqueda);
        await Bien(await GuardarSocio(t, "  "));
        Assert.Null(Assert.Single((await LeerLista(t)).Proveedores).Busqueda);
    }

    [Fact]
    public async Task Solo_acepta_una_direccion_https_con_el_codigo_donde_no_cambia_el_servidor()
    {
        var t = await Nuevo();
        var casos = JsonDocument.Parse(await File.ReadAllTextAsync(RutaDeEjemplos("busqueda.json"))).RootElement;

        foreach (var valida in casos.GetProperty("validas").EnumerateArray().Select(c => c.GetString()!))
        {
            await Bien(await GuardarSocio(t, valida));
            Assert.Equal(valida, Assert.Single((await LeerLista(t)).Proveedores).Busqueda);
        }
        var antes = Assert.Single((await LeerLista(t)).Proveedores).Busqueda;
        foreach (var mala in casos.GetProperty("invalidas").EnumerateArray().Select(c => c.GetString()!)
                     .Append(Direccion + new string('a', 500)))
        {
            var respuesta = await GuardarSocio(t, mala);
            Assert.Equal((mala, HttpStatusCode.BadRequest, "busqueda_invalida"),
                (mala, respuesta.StatusCode, await Servidor.Codigo(respuesta)));
        }
        Assert.Equal(antes, Assert.Single((await LeerLista(t)).Proveedores).Busqueda);
    }

    [Fact]
    public async Task El_Cajero_no_ve_ni_usa_nada_de_esto()
    {
        var t = await Nuevo();
        await Bien(await DelArroz(t.Dueno, t, ElPrecio));
        await Bien(await DeLaSilla(t.Dueno, t, ElPrecio));
        await Bien(await GuardarSocio(t, Direccion));

        foreach (var ruta in Rutas) await NoHayNadaEn(await t.Cajero.GetAsync(ruta));
        foreach (var respuesta in new[]
                 {
                     await DelArroz(t.Cajero, t, "1"), await DeLaSilla(t.Cajero, t, "1"),
                     await GuardarSocio(t with { Dueno = t.Cajero }, Direccion),
                 })
            Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));
    }

    [Theory]
    [InlineData("codigosDelProveedor")]
    [InlineData("compras")]
    public async Task Apagada_no_sale_en_ninguna_respuesta_y_al_encenderla_vuelve(string funcion)
    {
        var t = await Nuevo();
        await Bien(await DelArroz(t.Dueno, t, ElPrecio));
        await Bien(await GuardarSocio(t, Direccion));

        await Poner(t.Dueno, funcion, false);

        foreach (var ruta in Rutas) await NoHayNadaEn(await t.Dueno.GetAsync(ruta));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await DelArroz(t.Dueno, t, "1")));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await DeLaSilla(t.Dueno, t, "1")));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await GuardarSocio(t, "")));
        // Corregir su nombre tampoco la quita.
        if (funcion == "codigosDelProveedor") await NoHayNadaEn(await GuardarSocio(t, null));

        await Poner(t.Dueno, funcion, true);
        var lista = await LeerLista(t);
        Assert.Equal(Direccion, Assert.Single(lista.Proveedores).Busqueda);
        Assert.Equal(ElPrecio, Assert.Single(lista.Confirmados).Precio);
    }

    public void Dispose() => _servidor.Dispose();

    private static readonly string[] Rutas =
    [
        "encargos", "lista-de-compras", "viaje/por-llegar", "productos", "productos/proveedores", "proveedores",
        "configuracion", "entradas", "entradas/sin-costo", "existencias", "funciones",
    ];

    private record Tienda(
        Guid Id, Guid UsuarioId, HttpClient Dueno, HttpClient Cajero, Guid Arroz, Guid Encargo, Guid Silla, Guid Socio);

    /// <summary>Con las tres Funciones encendidas, y una silla encargada que no es Producto.</summary>
    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        foreach (var funcion in new[] { "encargos", "compras", "codigosDelProveedor" }) await Poner(dueno, funcion, true);
        var arroz = new Producto(id, Guid.NewGuid(), "Arroz 10 lb", 58m);
        var cliente = new Cliente(id, Guid.NewGuid(), "Marta Pérez", "5555-0101");
        var socio = Guid.NewGuid();
        await _servidor.Repositorio.CrearProducto(arroz);
        await _servidor.Repositorio.CrearCliente(cliente, false);
        await _servidor.Repositorio.GuardarProveedor(new(id, socio, "PriceSmart socio", "", ""));
        var (encargo, silla) = (Guid.NewGuid(), Guid.NewGuid());
        await Bien(await dueno.PutAsJsonAsync($"encargos/{encargo}", new JsonObject
        {
            ["clienteId"] = cliente.Id,
            ["anotadoEn"] = "2026-12-31T12:00:00-06:00",
            ["lineas"] = new JsonArray(new JsonObject
            {
                ["id"] = silla,
                ["descripcion"] = "Silla",
                ["cantidad"] = "1",
                ["precio"] = "350",
            }),
        }));
        var usuario = (await _servidor.Repositorio.Usuarios()).Single(u => u.NegocioId == id && u.Rol == Rol.Dueno).Id;
        return new(id, usuario, dueno, cajero, arroz.Id, encargo, silla, socio);
    }

    private static Task<HttpResponseMessage> DelArroz(HttpClient usuario, Tienda t, string precio) =>
        usuario.PostAsJsonAsync($"productos/{t.Arroz}/precios-confirmados/{t.Socio}", new { precio });

    private static Task<HttpResponseMessage> DeLaSilla(HttpClient usuario, Tienda t, string precio) =>
        usuario.PostAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Silla}/precios-confirmados/{t.Socio}", new { precio });

    private static Task<HttpResponseMessage> GuardarSocio(Tienda t, string? busqueda) =>
        t.Dueno.PutAsJsonAsync($"proveedores/{t.Socio}",
            new { nombre = "PriceSmart socio", telefono = "", nota = "", busqueda });

    private static async Task Entrar(Tienda t) => await Bien(await t.Dueno.PostAsJsonAsync("entradas", new
    {
        id = Guid.NewGuid(),
        fecha = DateOnly.FromDateTime(DateTime.UtcNow),
        deQuien = "",
        nota = "",
        proveedorId = t.Socio,
        lineas = new[] { new { productoId = t.Arroz, cantidad = "1", costo = "44" } },
    }));

    private static async Task<Lista> LeerLista(Tienda t) =>
        await Servidor.Leer<Lista>(await t.Dueno.GetAsync("lista-de-compras"));

    private static async Task Poner(HttpClient dueno, string funcion, bool encendida) =>
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion, encendida }));

    private static async Task NoHayNadaEn(HttpResponseMessage respuesta)
    {
        var texto = await respuesta.Content.ReadAsStringAsync();
        Assert.DoesNotContain(ElPrecio, texto);
        Assert.DoesNotContain("ejemplo.com", texto);
    }

    [Fact]
    public void Lo_comprado_se_compara_con_el_que_dicen_los_ejemplos()
    {
        var (cosa, proveedorId) = (Cosa.DeLaTienda(Guid.NewGuid()), Guid.NewGuid());
        var ejemplos = JsonDocument.Parse(File.ReadAllText(RutaDeEjemplos("precio-confirmado.json"))).RootElement;
        Assert.NotEqual(0, ejemplos.GetArrayLength());
        foreach (var e in ejemplos.EnumerateArray())
        {
            var confirmados = e.GetProperty("confirmados").EnumerateArray().Select(c => new PrecioConfirmado(
                cosa, proveedorId, Monto(c.GetProperty("precio"))!.Value, c.GetProperty("en").GetDateTime(), Guid.NewGuid(),
                c.GetProperty("hasta").Deserialize<DateTime?>()));
            Assert.Equal(
                (e.GetProperty("caso").GetString(), Monto(e.GetProperty("seComparaCon"))),
                (e.GetProperty("caso").GetString(), PrecioConfirmado.AlComprar(
                    confirmados, cosa, proveedorId, e.GetProperty("compradoEn").GetDateTime())));
        }

        static decimal? Monto(JsonElement texto) => texto.GetString() is { } monto
            ? decimal.Parse(monto, System.Globalization.CultureInfo.InvariantCulture) : null;
    }

    private static string RutaDeEjemplos(
        string archivo, [System.Runtime.CompilerServices.CallerFilePath] string aqui = "") =>
        Path.Combine(Path.GetDirectoryName(aqui)!, "..", "..", "..", "ejemplos", archivo);

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class PreciosConfirmadosEnMemoria(EnMemoria almacen) : PreciosConfirmadosPruebas(almacen), IClassFixture<EnMemoria>;

public class PreciosConfirmadosEnPostgres(EnPostgres almacen)
    : PreciosConfirmadosPruebas(almacen), IClassFixture<EnPostgres>;
