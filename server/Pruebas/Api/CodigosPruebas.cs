using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

public abstract class CodigosPruebas(IAlmacen almacen) : IDisposable
{
    private const string DelArroz = "000123", DeLaSilla = "000777";

    private readonly Servidor _servidor = new(almacen);

    private record CodigoLeido(Guid ProveedorId, string Codigo);
    private record Lista(Dictionary<Guid, CodigoLeido[]> Codigos, DeProducto[] DeProductos);
    private record DeProducto(Guid ProductoId, Guid ProveedorId);
    private record EncargoLeido(Guid Id, LineaLeida[] Lineas);
    private record LineaLeida(Guid Id, CodigoLeido[] Codigos);
    private record RespuestaDeCola(Guid Id, string? Rechazo);

    [Fact]
    public async Task El_Dueno_guarda_el_codigo_de_un_Producto_tal_cual_y_lo_baja_con_la_lista()
    {
        var t = await Nuevo();

        await Bien(await DeUnProducto(t.Dueno, t, "  000 12-a/Ñ  "));

        var lista = await Servidor.Leer<Lista>(await t.Dueno.GetAsync("lista-de-compras"));
        Assert.Equal([new(t.Socio, "000 12-a/Ñ")], lista.Codigos[t.Arroz]);
        Assert.Equal([new(t.Arroz, t.Socio)], lista.DeProductos);

        await Bien(await DeUnProducto(t.Dueno, t, null));
        Assert.Empty((await Servidor.Leer<Lista>(await t.Dueno.GetAsync("lista-de-compras"))).Codigos);
    }

    [Fact]
    public async Task No_acepta_un_codigo_vacio_muy_largo_o_con_saltos_de_linea()
    {
        var t = await Nuevo();

        await Bien(await DeUnProducto(t.Dueno, t, new string('0', 50)));
        foreach (var malo in new[] { "", "   ", new string('0', 51), "12\n34", "12\u000034" })
        {
            var enProducto = await DeUnProducto(t.Dueno, t, malo);
            Assert.Equal((HttpStatusCode.BadRequest, "datos_invalidos"), (enProducto.StatusCode, await Servidor.Codigo(enProducto)));
            var enEncargo = await t.Dueno.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(Linea("Silla", (t.Socio, malo))));
            Assert.Equal("datos_invalidos", await Servidor.Codigo(enEncargo));
        }
    }

    [Fact]
    public async Task Algo_descrito_en_un_Encargo_lleva_su_codigo_y_se_puede_corregir()
    {
        var t = await Nuevo();
        var (id, silla) = (Guid.NewGuid(), Linea("Silla", (t.Socio, $" {DeLaSilla} ")));

        var anotado = await Servidor.Leer<EncargoLeido>(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(silla)));
        Assert.Equal([new(t.Socio, DeLaSilla)], anotado.Lineas[0].Codigos);

        await Bien(await DeUnaLinea(t.Dueno, id, Id(silla), t.Mayoreo, "S-1"));
        var corregido = await Servidor.Leer<EncargoLeido>(await DeUnaLinea(t.Dueno, id, Id(silla), t.Socio, null));
        Assert.Equal([new(t.Mayoreo, "S-1")], corregido.Lineas[0].Codigos);
        Assert.Equal([new(t.Mayoreo, "S-1")], (await Encargos(t.Dueno)).Single().Lineas[0].Codigos);
    }

    [Fact]
    public async Task El_codigo_de_un_Producto_no_se_guarda_en_la_linea_del_Encargo()
    {
        var t = await Nuevo();
        var (id, arroz) = (Guid.NewGuid(), Linea("Arroz", producto: t.Arroz));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(arroz)));

        var alAnotar = await t.Dueno.PutAsJsonAsync(
            $"encargos/{Guid.NewGuid()}", t.Datos(Linea("Arroz", (t.Socio, "1"), t.Arroz)));
        var despues = await DeUnaLinea(t.Dueno, id, Id(arroz), t.Socio, "1");

        Assert.Equal("datos_invalidos", await Servidor.Codigo(alAnotar));
        Assert.Equal("linea_desconocida", await Servidor.Codigo(despues));
    }

    [Fact]
    public async Task No_acepta_algo_de_otro_Negocio()
    {
        var (t, otra) = (await Nuevo(), await Nuevo());
        var (id, silla) = (Guid.NewGuid(), Linea("Silla"));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(silla)));

        foreach (var (respuesta, codigo) in new[]
                 {
                     (await DeUnProducto(t.Dueno, t with { Arroz = otra.Arroz }, "1"), "producto_desconocido"),
                     (await DeUnProducto(t.Dueno, t with { Socio = otra.Socio }, "1"), "proveedor_desconocido"),
                     (await DeUnaLinea(t.Dueno, id, Id(silla), otra.Socio, "1"), "proveedor_desconocido"),
                     (await DeUnaLinea(otra.Dueno, id, Id(silla), otra.Socio, "1"), "linea_desconocida"),
                     (await t.Dueno.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(Linea("x", (otra.Socio, "1")))),
                         "proveedor_desconocido"),
                 })
            Assert.Equal(codigo, await Servidor.Codigo(respuesta));
    }

    [Fact]
    public async Task El_Cajero_no_recibe_ni_pone_codigos_por_ninguna_ruta()
    {
        var t = await Nuevo();
        var (id, silla) = (Guid.NewGuid(), Linea("Silla", (t.Socio, DeLaSilla)));
        await Bien(await DeUnProducto(t.Dueno, t, DelArroz));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(silla)));

        foreach (var ruta in Rutas) await NoHayCodigosEn(await t.Cajero.GetAsync(ruta));
        // Repetir el id de un Encargo del Dueño tampoco lo enseña.
        await NoHayCodigosEn(await t.Cajero.PutAsJsonAsync($"encargos/{id}", t.Datos(Linea("x"))));
        // Ni recibir un Anticipo, que devuelve el Encargo.
        var (caja, turno) = (Guid.NewGuid(), Guid.NewGuid());
        await Bien(await t.Dueno.PutAsync($"cajas/{caja}", null));
        Assert.Null(await Cola(t.Cajero, turno, new()
        {
            ["cajaId"] = caja,
            ["abiertoEn"] = "2026-12-31T12:00:00-06:00",
            ["fondoInicial"] = "0",
        }, "turno"));
        var anticipo = await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", new
        {
            encargoId = id,
            turnoId = turno,
            numero = "C1-0001",
            monto = "10",
            metodo = "efectivo",
            recibidoEn = "2026-12-31T12:00:00-06:00",
            total = "100",
            dejado = "10",
        });
        await Bien(anticipo);
        await NoHayCodigosEn(anticipo);
        foreach (var respuesta in new[]
                 {
                     await DeUnProducto(t.Cajero, t, "9"), await DeUnaLinea(t.Cajero, id, Id(silla), t.Socio, "9"),
                     await t.Cajero.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(Linea("Mesa", (t.Socio, "9")))),
                 })
            Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));
        Assert.Equal("solo_dueno", await Cola(t.Cajero, Guid.NewGuid(), t.Datos(Linea("Mesa", (t.Socio, "9")))));
    }

    [Theory]
    [InlineData("codigosDelProveedor")]
    [InlineData("compras")]
    public async Task Apagada_no_sale_en_ninguna_respuesta_y_al_encenderla_vuelve(string funcion)
    {
        var t = await Nuevo();
        var (id, silla) = (Guid.NewGuid(), Linea("Silla", (t.Socio, DeLaSilla)));
        await Bien(await DeUnProducto(t.Dueno, t, DelArroz));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(silla)));

        await Poner(t.Dueno, funcion, false);

        foreach (var ruta in Rutas) await NoHayCodigosEn(await t.Dueno.GetAsync(ruta));
        await NoHayCodigosEn(await t.Dueno.PutAsJsonAsync($"encargos/{id}/lineas/{Id(silla)}/precio", new { precio = "9" }));
        await NoHayCodigosEn(await t.Dueno.PutAsync($"productos/{t.Arroz}/proveedores/{t.Socio}", null));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await DeUnProducto(t.Dueno, t, "9")));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await DeUnaLinea(t.Dueno, id, Id(silla), t.Socio, "9")));

        await Poner(t.Dueno, funcion, true);
        var lista = await Servidor.Leer<Lista>(await t.Dueno.GetAsync("lista-de-compras"));
        Assert.Equal([new(t.Socio, DelArroz)], lista.Codigos[t.Arroz]);
        Assert.Equal([new(t.Socio, DeLaSilla)], (await Encargos(t.Dueno)).Single().Lineas[0].Codigos);
    }

    [Fact]
    public async Task Lo_anotado_sin_conexion_con_codigo_sube_aunque_la_Funcion_se_haya_apagado()
    {
        var t = await Nuevo();
        await Poner(t.Dueno, "codigosDelProveedor", false);
        var (id, silla) = (Guid.NewGuid(), Linea("Silla", (t.Socio, DeLaSilla)));

        Assert.Null(await Cola(t.Dueno, id, t.Datos(silla)));
        Assert.Null(await Cola(t.Dueno, id, t.Datos(silla)));

        await NoHayCodigosEn(await t.Dueno.GetAsync("encargos"));
        await Poner(t.Dueno, "codigosDelProveedor", true);
        Assert.Equal([new(t.Socio, DeLaSilla)], (await Encargos(t.Dueno)).Single().Lineas[0].Codigos);
    }

    public void Dispose() => _servidor.Dispose();

    /// <summary>Todo lo que se puede leer, lo vea o no cada quien.</summary>
    private static readonly string[] Rutas =
    [
        "encargos", "lista-de-compras", "productos", "productos/proveedores", "proveedores", "clientes", "configuracion",
        "entradas", "existencias", "funciones", "viajes",
    ];

    private record Tienda(
        Guid Id, HttpClient Dueno, HttpClient Cajero, Guid Cliente, Guid Arroz, Guid Socio, Guid Mayoreo)
    {
        public JsonObject Datos(params JsonObject[] lineas) => new()
        {
            ["clienteId"] = Cliente,
            ["anotadoEn"] = "2026-12-31T12:00:00-06:00",
            ["lineas"] = new JsonArray([.. lineas.Select(l => l.DeepClone())]),
        };
    }

    /// <summary>Con las tres Funciones encendidas.</summary>
    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        foreach (var funcion in new[] { "encargos", "compras", "codigosDelProveedor" }) await Poner(dueno, funcion, true);
        var arroz = new Producto(id, Guid.NewGuid(), "Arroz 10 lb", 58m);
        var cliente = new Cliente(id, Guid.NewGuid(), "Marta Pérez", "5555-0101");
        var (socio, mayoreo) = (Guid.NewGuid(), Guid.NewGuid());
        await _servidor.Repositorio.CrearProducto(arroz);
        await _servidor.Repositorio.CrearCliente(cliente, false);
        await _servidor.Repositorio.GuardarProveedor(new(id, socio, "PriceSmart socio", "", ""));
        await _servidor.Repositorio.GuardarProveedor(new(id, mayoreo, "Mayoreo", "", ""));
        return new(id, dueno, cajero, cliente.Id, arroz.Id, socio, mayoreo);
    }

    private static JsonObject Linea(string descripcion, (Guid Proveedor, string Codigo)? codigo = null, Guid? producto = null)
    {
        var linea = new JsonObject
        {
            ["id"] = Guid.NewGuid(),
            ["productoId"] = producto,
            ["descripcion"] = descripcion,
            ["cantidad"] = "1",
            ["precio"] = "100",
        };
        if (codigo is { } c)
            linea["codigos"] = new JsonArray(new JsonObject { ["proveedorId"] = c.Proveedor, ["codigo"] = c.Codigo });
        return linea;
    }

    private static Guid Id(JsonObject linea) => linea["id"]!.GetValue<Guid>();

    private static Task<HttpResponseMessage> DeUnProducto(HttpClient usuario, Tienda t, string? codigo) =>
        usuario.PutAsJsonAsync($"productos/{t.Arroz}/codigos/{t.Socio}", new { codigo });

    private static Task<HttpResponseMessage> DeUnaLinea(
        HttpClient usuario, Guid encargo, Guid linea, Guid proveedor, string? codigo) =>
        usuario.PutAsJsonAsync($"encargos/{encargo}/lineas/{linea}/codigos/{proveedor}", new { codigo });

    private static async Task<EncargoLeido[]> Encargos(HttpClient usuario) =>
        await Servidor.Leer<EncargoLeido[]>(await usuario.GetAsync("encargos"));

    private static async Task<string?> Cola(HttpClient usuario, Guid id, JsonObject datos, string tipo = "encargo") =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo, datos } }))).Rechazo;

    private static async Task Poner(HttpClient dueno, string funcion, bool encendida) =>
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion, encendida }));

    private static async Task NoHayCodigosEn(HttpResponseMessage respuesta)
    {
        var texto = await respuesta.Content.ReadAsStringAsync();
        Assert.DoesNotContain(DelArroz, texto);
        Assert.DoesNotContain(DeLaSilla, texto);
    }

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class CodigosEnMemoria(EnMemoria almacen) : CodigosPruebas(almacen), IClassFixture<EnMemoria>;

public class CodigosEnPostgres(EnPostgres almacen) : CodigosPruebas(almacen), IClassFixture<EnPostgres>;
