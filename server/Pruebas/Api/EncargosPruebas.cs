using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

public abstract class EncargosPruebas(IAlmacen almacen) : IDisposable
{
    private static readonly byte[] Png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];

    private readonly Servidor _servidor = new(almacen);

    private record ClienteLeido(Guid Id, string Nombre, string Telefono);
    private record EncargoLeido(Guid Id, Guid ClienteId, string? Nota, DateTime AnotadoEn, LineaLeida[] Lineas);
    private record LineaLeida(
        Guid Id, Guid? ProductoId, string Descripcion, string Cantidad, string Precio, string? CostoEstimado,
        string? Enlace, Guid? FotoId, string Estado, CambioLeido[] Cambios);
    private record CambioLeido(string Usuario, DateTime En, string Antes, string Despues);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record Estado(string Funcion, bool Encendida, MotivoLeido? Motivo);
    private record MotivoLeido(string Codigo, int Cantidad);

    [Fact]
    public async Task El_Dueno_anota_un_Encargo_de_un_Producto_y_de_algo_descrito_y_lo_ve()
    {
        var t = await Nuevo();
        var arroz = new Producto(t.Id, Guid.NewGuid(), "Arroz 10 lb", 58m);
        await _servidor.Repositorio.CrearProducto(arroz);
        var foto = Guid.NewGuid();
        await Bien(await Subir(t.Dueno, foto, Png));
        var id = Guid.NewGuid();

        var anotado = await Servidor.Leer<EncargoLeido>(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(
            Linea("Arroz 10 lb", precio: "58", cantidad: "2.5", costo: "48.10", producto: arroz.Id),
            Linea("Silla blanca", enlace: "https://ejemplo.com/silla?a=1", foto: foto))));

        var leido = Assert.Single(await Encargos(t.Dueno));
        Assert.Equal(id, anotado.Id);
        Assert.Equal(id, leido.Id);
        Assert.Equal(t.Cliente, leido.ClienteId);
        Assert.Equal("Color claro", leido.Nota);
        Assert.Equal(new DateTime(2026, 12, 31, 18, 0, 0, DateTimeKind.Utc), leido.AnotadoEn.ToUniversalTime());
        var (uno, dos) = (leido.Lineas[0], leido.Lineas[1]);
        Assert.Equal((arroz.Id, "Arroz 10 lb", 2.5m, 58m, 48.10m, "pendiente"),
            (uno.ProductoId, uno.Descripcion, Monto(uno.Cantidad), Monto(uno.Precio), Monto(uno.CostoEstimado!), uno.Estado));
        Assert.Equal((null, "Silla blanca", null, "https://ejemplo.com/silla?a=1", foto),
            (dos.ProductoId, dos.Descripcion, dos.CostoEstimado, dos.Enlace, dos.FotoId));
    }

    [Fact]
    public async Task El_Cajero_anota_pero_ninguna_respuesta_le_da_el_costo_ni_el_porcentaje()
    {
        var t = await Nuevo();
        var (delDueno, delCajero) = (Guid.NewGuid(), Guid.NewGuid());
        var conCosto = Linea("Silla", precio: "342", costo: "777.77");
        var anotado = await t.Dueno.PutAsJsonAsync($"encargos/{delDueno}", t.Datos(conCosto));
        Assert.Contains("777.77", await anotado.Content.ReadAsStringAsync());
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{delCajero}", t.Datos(Linea("Mesa"))));
        await Bien(await t.Dueno.PutAsJsonAsync(
            $"encargos/{delDueno}/lineas/{Id(conCosto)}/precio", new { precio = "350" }));

        foreach (var ruta in new[] { "encargos", "configuracion", "productos", "clientes" })
            Assert.DoesNotContain("777.77", await t.Cajero.GetStringAsync(ruta));
        // Repetir el id de un Encargo del Dueño tampoco lo enseña.
        Assert.DoesNotContain("777.77", await (await t.Cajero.PutAsJsonAsync(
            $"encargos/{delDueno}", t.Datos(Linea("x")))).Content.ReadAsStringAsync());
        Assert.Equal(2, (await Encargos(t.Cajero)).Length);
        Assert.Equal(HttpStatusCode.Forbidden, (await t.Cajero.GetAsync("porcentaje-sugerido")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,
            (await t.Cajero.PutAsJsonAsync("porcentaje-sugerido", new { porcentaje = "5" })).StatusCode);
    }

    [Fact]
    public async Task El_Cajero_no_puede_poner_el_costo_ni_cambiar_el_precio()
    {
        var t = await Nuevo();
        var (id, linea) = (Guid.NewGuid(), Linea("Silla"));

        var conCosto = await t.Cajero.PutAsJsonAsync($"encargos/{id}", t.Datos(Linea("Silla", costo: "10")));
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{id}", t.Datos(linea)));
        var precio = await t.Cajero.PutAsJsonAsync($"encargos/{id}/lineas/{Id(linea)}/precio", new { precio = "1" });

        Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (conCosto.StatusCode, await Servidor.Codigo(conCosto)));
        Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (precio.StatusCode, await Servidor.Codigo(precio)));
    }

    [Fact]
    public async Task Cambiar_el_precio_queda_en_el_historial_que_ven_los_dos()
    {
        var t = await Nuevo();
        var (id, linea) = (Guid.NewGuid(), Linea("Silla", precio: "342"));
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{id}", t.Datos(linea)));
        var antes = DateTime.UtcNow.AddSeconds(-1);

        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}/lineas/{Id(linea)}/precio", new { precio = "350.50" }));

        foreach (var usuario in new[] { t.Dueno, t.Cajero })
        {
            var leida = Assert.Single(await Encargos(usuario)).Lineas[0];
            Assert.Equal(350.50m, Monto(leida.Precio));
            var cambio = Assert.Single(leida.Cambios);
            Assert.Equal(("Ana", 342m, 350.50m), (cambio.Usuario, Monto(cambio.Antes), Monto(cambio.Despues)));
            Assert.InRange(cambio.En.ToUniversalTime(), antes, DateTime.UtcNow.AddSeconds(1));
        }
    }

    [Fact]
    public async Task Un_precio_decidido_viendo_uno_que_ya_cambio_se_rechaza()
    {
        var t = await Nuevo();
        var (id, linea) = (Guid.NewGuid(), Linea("Silla", precio: "342"));
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{id}", t.Datos(linea)));
        Task<HttpResponseMessage> Cambiar(string precio, string antes) =>
            t.Dueno.PutAsJsonAsync($"encargos/{id}/lineas/{Id(linea)}/precio", new { precio, antes });
        await Bien(await Cambiar("350", "342"));

        var tarde = await Cambiar("360", "342");
        await Bien(await Cambiar("350", "342")); // repetir el que ya quedó no molesta

        Assert.Equal((HttpStatusCode.Conflict, "precio_ya_cambio"), (tarde.StatusCode, await Servidor.Codigo(tarde)));
        var leida = Assert.Single(await Encargos(t.Dueno)).Lineas[0];
        Assert.Equal(350m, Monto(leida.Precio));
        Assert.Single(leida.Cambios);
    }

    [Fact]
    public async Task No_cambia_el_precio_de_algo_ya_entregado()
    {
        var t = await Nuevo();
        var linea = new LineaDeEncargo(Guid.NewGuid(), null, "Silla", 1, 10, null, null, null, EstadoDeLinea.Entregado);
        var id = Guid.NewGuid();
        await _servidor.Repositorio.CrearEncargo(
            new(t.Id, id, t.Cliente, null, Guid.Parse(t.Dueno.DefaultRequestHeaders.GetValues("X-Usuario").Single()),
                DateTime.UtcNow, [linea]), false);

        var cambio = await t.Dueno.PutAsJsonAsync($"encargos/{id}/lineas/{linea.Id}/precio", new { precio = "9" });

        Assert.Equal("linea_cerrada", await Servidor.Codigo(cambio));
        Assert.Equal(10m, Monto((await Encargos(t.Dueno))[0].Lineas[0].Precio));
    }

    [Theory]
    [InlineData("descripcion", " ", "datos_invalidos")]
    [InlineData("descripcion", "a\0b", "datos_invalidos")]
    [InlineData("cantidad", "0", "datos_invalidos")]
    [InlineData("cantidad", "1.2345", "datos_invalidos")]
    [InlineData("precio", "0", "datos_invalidos")]
    [InlineData("precio", "-5", "datos_invalidos")]
    [InlineData("precio", "1.005", "datos_invalidos")]
    [InlineData("precio", "99999999999999", "datos_invalidos")]
    [InlineData("costoEstimado", "-1", "datos_invalidos")]
    [InlineData("enlace", "javascript:alert(1)", "enlace_invalido")]
    [InlineData("enlace", "ftp://ejemplo.com", "enlace_invalido")]
    [InlineData("enlace", "ejemplo.com/silla", "enlace_invalido")]
    [InlineData("productoId", "99999999-9999-4999-8999-999999999999", "producto_desconocido")]
    [InlineData("fotoId", "99999999-9999-4999-8999-999999999999", "foto_desconocida")]
    public async Task Rechaza_una_linea_con_datos_malos_por_la_ruta_y_por_la_cola(string campo, string valor, string codigo)
    {
        var t = await Nuevo();
        var linea = Linea("Silla");
        linea[campo] = valor;

        var ruta = await t.Dueno.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(linea));
        var cola = await Cola(t.Dueno, Guid.NewGuid(), t.Datos(linea));

        Assert.Equal(codigo, await Servidor.Codigo(ruta));
        Assert.Equal(codigo, cola.Rechazo);
        Assert.Empty(await Encargos(t.Dueno));
    }

    [Fact]
    public async Task Rechaza_un_Encargo_sin_lineas_con_lineas_repetidas_o_de_un_Cliente_ajeno()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());
        var linea = Linea("Silla");

        Assert.Equal("datos_invalidos", (await Cola(t.Dueno, Guid.NewGuid(), t.Datos())).Rechazo);
        Assert.Equal("datos_invalidos", (await Cola(t.Dueno, Guid.NewGuid(), t.Datos(linea, linea))).Rechazo);
        Assert.Equal("cliente_desconocido", (await Cola(t.Dueno, Guid.NewGuid(), otro.Datos(linea))).Rechazo);
        Assert.Equal("datos_invalidos", (await Cola(t.Dueno, Guid.NewGuid(),
            new JsonObject { ["clienteId"] = t.Cliente, ["anotadoEn"] = "2026-12-31T18:00:00Z", ["lineas"] = new JsonArray((JsonNode?)null) })).Rechazo);
    }

    [Fact]
    public async Task La_cola_no_duplica_al_reintentar_y_acepta_lo_tarde_con_la_Funcion_apagada()
    {
        var t = await Nuevo();
        await Apagar(t.Dueno);
        var (id, datos) = (Guid.NewGuid(), t.Datos(Linea("Silla")));

        var porRuta = await t.Cajero.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", datos);
        Assert.Equal("funcion_apagada", await Servidor.Codigo(porRuta));

        Assert.Equal(new(id, null), await Cola(t.Cajero, id, datos));
        Assert.Equal(new(id, null), await Cola(t.Cajero, id, datos));
        Assert.Equal(id, Assert.Single(await Encargos(t.Cajero)).Id);
    }

    [Fact]
    public async Task La_cola_tampoco_le_acepta_el_costo_al_Cajero()
    {
        var t = await Nuevo();

        Assert.Equal("solo_dueno", (await Cola(t.Cajero, Guid.NewGuid(), t.Datos(Linea("Silla", costo: "9")))).Rechazo);
    }

    [Fact]
    public async Task Un_reloj_adelantado_no_deja_Encargos_en_el_futuro()
    {
        var t = await Nuevo();
        var datos = t.Datos(Linea("Silla"));
        datos["anotadoEn"] = "2099-01-01T00:00:00Z";

        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", datos));

        Assert.True(Assert.Single(await Encargos(t.Cajero)).AnotadoEn.ToUniversalTime() <= DateTime.UtcNow);
    }

    [Fact]
    public async Task No_se_apaga_con_Encargos_abiertos_y_dice_cuantos()
    {
        var t = await Nuevo();
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(Linea("Silla"))));
        await Bien(await t.Cajero.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", t.Datos(Linea("Mesa"))));

        var apagar = await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = false });

        Assert.Equal("no_se_puede_apagar", await Servidor.Codigo(apagar));
        var estados = await Servidor.Leer<Estado[]>(await t.Dueno.GetAsync("funciones"));
        Assert.Equal(new Estado("encargos", true, new("encargos_abiertos", 2)), estados[0]);
    }

    [Fact]
    public async Task Registra_Clientes_y_un_telefono_repetido_responde_con_el_que_ya_existe()
    {
        var t = await Nuevo();
        var (rosa, otra) = (Guid.NewGuid(), Guid.NewGuid());

        var nueva = await Registrar(t.Cajero, rosa, "Rosa Tista", "4444-1111");
        var repetido = await Registrar(t.Cajero, otra, "Rosa T.", "44441111");
        var aunAsi = await Registrar(t.Cajero, otra, "Rosa T.", "44441111", aunqueSeRepita: true);

        Assert.Equal(new(rosa, "Rosa Tista", "4444-1111"), nueva);
        Assert.Equal(nueva, repetido);
        Assert.Equal(new(otra, "Rosa T.", "44441111"), aunAsi);
        var clientes = await Servidor.Leer<ClienteLeido[]>(await t.Dueno.GetAsync("clientes"));
        Assert.Equal(["Marta Pérez", "Rosa T.", "Rosa Tista"], clientes.Select(c => c.Nombre));
    }

    [Theory]
    [InlineData("", "4444-1111")]
    [InlineData("Rosa", "no tiene")]
    public async Task Un_Cliente_pide_nombre_y_telefono(string nombre, string telefono)
    {
        var t = await Nuevo();

        var respuesta = await t.Cajero.PutAsJsonAsync($"clientes/{Guid.NewGuid()}", new { nombre, telefono });

        Assert.Equal("datos_invalidos", await Servidor.Codigo(respuesta));
    }

    [Fact]
    public async Task Una_foto_se_lee_solo_desde_su_Negocio()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());
        var id = Guid.NewGuid();
        await Bien(await Subir(t.Cajero, id, Png));

        var leida = await t.Dueno.GetAsync($"fotos/{id}");

        Assert.Equal("image/png", leida.Content.Headers.ContentType!.MediaType);
        Assert.Equal(Png, await leida.Content.ReadAsByteArrayAsync());
        Assert.Equal(HttpStatusCode.NotFound, (await otro.Dueno.GetAsync($"fotos/{id}")).StatusCode);
        var encargo = await otro.Dueno.PutAsJsonAsync($"encargos/{Guid.NewGuid()}", otro.Datos(Linea("x", foto: id)));
        Assert.Equal("foto_desconocida", await Servidor.Codigo(encargo));
    }

    [Fact]
    public async Task Rechaza_una_foto_que_no_es_imagen_o_pesa_de_mas()
    {
        var t = await Nuevo();

        var html = await Subir(t.Cajero, Guid.NewGuid(), "<script>alert(1)</script>"u8.ToArray());
        var grande = await Subir(t.Cajero, Guid.NewGuid(), [.. Png, .. new byte[5 * 1024 * 1024]]);

        Assert.Equal("foto_invalida", await Servidor.Codigo(html));
        Assert.Equal("foto_muy_grande", await Servidor.Codigo(grande));
    }

    [Fact]
    public async Task Un_Encargo_de_un_Producto_no_cambia_sus_Existencias()
    {
        var t = await Nuevo();
        var producto = new Producto(t.Id, Guid.NewGuid(), "Arroz", 58m);
        await _servidor.Repositorio.CrearProducto(producto);
        await Bien(await t.Dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-28",
            deQuien = "",
            nota = "",
            proveedorId = (Guid?)null,
            lineas = new[] { new { productoId = producto.Id, cantidad = "12", costo = "48.50" } },
        }));
        var antes = await (await t.Dueno.GetAsync("existencias")).Content.ReadAsStringAsync();
        Assert.Contains("12", antes);

        var linea = Linea("Arroz", cantidad: "3", producto: producto.Id);
        var id = Guid.NewGuid();
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(linea)));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}/lineas/{Id(linea)}/precio", new { precio = "60" }));

        Assert.Equal(antes, await (await t.Dueno.GetAsync("existencias")).Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Cualquier_Usuario_marca_Llego_con_Compras_apagada_y_lo_demas_sigue_abierto()
    {
        var t = await Nuevo();
        var (id, silla, mesa) = (Guid.NewGuid(), Linea("Silla", costo: "777.77"), Linea("Mesa"));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(silla, mesa)));

        var delCajero = await Llego(t.Cajero, id, Id(silla));
        Assert.DoesNotContain("777.77", await delCajero.Content.ReadAsStringAsync());
        Assert.Equal(["tienda", "pendiente"], (await Servidor.Leer<EncargoLeido>(delCajero)).Lineas.Select(l => l.Estado));

        // Repetirlo, también desde otro dispositivo, no cambia nada.
        var delDueno = await Servidor.Leer<EncargoLeido>(await Llego(t.Dueno, id, Id(silla)));
        Assert.Equal(["tienda", "pendiente"], delDueno.Lineas.Select(l => l.Estado));
        Assert.Equal(["tienda", "pendiente"], Assert.Single(await Encargos(t.Cajero)).Lineas.Select(l => l.Estado));
    }

    [Fact]
    public async Task Llego_se_rechaza_en_lo_cerrado_en_otro_Negocio_y_con_Encargos_apagada()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());
        var linea = new LineaDeEncargo(Guid.NewGuid(), null, "Silla", 1, 10, null, null, null, EstadoDeLinea.Entregado);
        var id = Guid.NewGuid();
        await _servidor.Repositorio.CrearEncargo(
            new(t.Id, id, t.Cliente, null, Guid.Parse(t.Dueno.DefaultRequestHeaders.GetValues("X-Usuario").Single()),
                DateTime.UtcNow, [linea]), false);

        Assert.Equal("linea_cerrada", await Servidor.Codigo(await Llego(t.Dueno, id, linea.Id)));
        Assert.Equal("linea_cerrada", await Servidor.Codigo(await Llego(otro.Dueno, id, linea.Id)));
        await Apagar(t.Dueno);
        Assert.Equal("funcion_apagada", await Servidor.Codigo(await Llego(t.Dueno, id, linea.Id)));
        Assert.Equal("entregado", Assert.Single(await Encargos(t.Dueno)).Lineas[0].Estado);
    }

    [Fact]
    public async Task Lo_apartado_no_entra_a_las_Existencias_disponibles()
    {
        var t = await Nuevo();
        var arroz = new Producto(t.Id, Guid.NewGuid(), "Arroz", 58m);
        var frijol = new Producto(t.Id, Guid.NewGuid(), "Frijol", 60m);
        await _servidor.Repositorio.CrearProducto(arroz);
        await _servidor.Repositorio.CrearProducto(frijol);
        await _servidor.Repositorio.RegistrarEntrada(new(t.Id, Guid.NewGuid(), new(2026, 12, 28), "", "",
            Guid.Parse(t.Dueno.DefaultRequestHeaders.GetValues("X-Usuario").Single()), [new(arroz.Id, 12m, 48.50m, null)]));
        var antes = await t.Dueno.GetStringAsync("existencias");
        Assert.Contains("12", antes);

        var (id, uno, dos) = (Guid.NewGuid(), Linea("Arroz", cantidad: "3", producto: arroz.Id),
            Linea("Frijol", cantidad: "2", producto: frijol.Id));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{id}", t.Datos(uno, dos)));
        await Bien(await Llego(t.Dueno, id, Id(uno)));
        await Bien(await Llego(t.Dueno, id, Id(dos)));

        Assert.Equal(antes, await t.Dueno.GetStringAsync("existencias"));
    }

    /// <summary>Los mismos que prueba la app.</summary>
    [Fact]
    public async Task Cumple_los_ejemplos_de_enlaces_y_fotos()
    {
        var t = await Nuevo();
        var ejemplos = JsonNode.Parse(File.ReadAllText(RutaDeEjemplos()))!;
        IEnumerable<string> Lista(string grupo, string cuales) =>
            ejemplos[grupo]![cuales]!.AsArray().Select(e => e!.GetValue<string>());
        async Task<string?> Enlace(string enlace) =>
            (await Cola(t.Dueno, Guid.NewGuid(), t.Datos(Linea("Silla", enlace: enlace)))).Rechazo;
        Task<HttpResponseMessage> Foto(string hex) => Subir(t.Cajero, Guid.NewGuid(), Convert.FromHexString(hex));

        foreach (var e in Lista("enlaces", "validos")) Assert.Equal((e, null), (e, await Enlace(e)));
        foreach (var e in Lista("enlaces", "invalidos")) Assert.Equal((e, "enlace_invalido"), (e, await Enlace(e)));
        foreach (var f in Lista("fotosEnHex", "validas")) Assert.Equal((f, HttpStatusCode.OK), (f, (await Foto(f)).StatusCode));
        foreach (var f in Lista("fotosEnHex", "invalidas"))
            Assert.Equal((f, "foto_invalida"), (f, await Servidor.Codigo(await Foto(f))));
    }

    private static string RutaDeEjemplos([System.Runtime.CompilerServices.CallerFilePath] string aqui = "") =>
        Path.Combine(Path.GetDirectoryName(aqui)!, "../../../ejemplos/encargos.json");

    [Fact]
    public async Task El_Dueno_cambia_el_porcentaje_sugerido()
    {
        var t = await Nuevo();
        Assert.Equal(20m, Monto((await Porcentaje(t.Dueno))["porcentaje"]!.GetValue<string>()));

        await Bien(await t.Dueno.PutAsJsonAsync("porcentaje-sugerido", new { porcentaje = "32.5" }));
        var malo = await t.Dueno.PutAsJsonAsync("porcentaje-sugerido", new { porcentaje = "-1" });

        Assert.Equal("datos_invalidos", await Servidor.Codigo(malo));
        Assert.Equal(32.5m, Monto((await Porcentaje(t.Dueno))["porcentaje"]!.GetValue<string>()));
    }

    public void Dispose() => _servidor.Dispose();

    private record Tienda(Guid Id, HttpClient Dueno, HttpClient Cajero, Guid Cliente)
    {
        public JsonObject Datos(params JsonObject[] lineas) => new()
        {
            ["clienteId"] = Cliente,
            ["nota"] = "Color claro",
            ["anotadoEn"] = "2026-12-31T12:00:00-06:00",
            ["lineas"] = new JsonArray([.. lineas.Select(l => l.DeepClone())]),
        };
    }

    /// <summary>Un Negocio con Encargos encendida y un Cliente.</summary>
    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true }));
        var cliente = await Registrar(cajero, Guid.NewGuid(), "Marta Pérez", "5555-0101");
        return new(id, dueno, cajero, cliente.Id);
    }

    private static JsonObject Linea(
        string descripcion, string precio = "100", string cantidad = "1", string? costo = null, Guid? producto = null,
        string? enlace = null, Guid? foto = null) => new()
        {
            ["id"] = Guid.NewGuid(),
            ["productoId"] = producto,
            ["descripcion"] = descripcion,
            ["cantidad"] = cantidad,
            ["precio"] = precio,
            ["costoEstimado"] = costo,
            ["enlace"] = enlace,
            ["fotoId"] = foto,
        };

    private static Guid Id(JsonObject linea) => linea["id"]!.GetValue<Guid>();

    private static decimal Monto(string texto) => decimal.Parse(texto, System.Globalization.CultureInfo.InvariantCulture);

    private static async Task<EncargoLeido[]> Encargos(HttpClient usuario) =>
        await Servidor.Leer<EncargoLeido[]>(await usuario.GetAsync("encargos"));

    private static async Task<JsonObject> Porcentaje(HttpClient dueno) =>
        await Servidor.Leer<JsonObject>(await dueno.GetAsync("porcentaje-sugerido"));

    private static async Task<ClienteLeido> Registrar(
        HttpClient usuario, Guid id, string nombre, string telefono, bool aunqueSeRepita = false) =>
        await Servidor.Leer<ClienteLeido>(
            await usuario.PutAsJsonAsync($"clientes/{id}", new { nombre, telefono, aunqueSeRepita }));

    private static Task<HttpResponseMessage> Subir(HttpClient usuario, Guid id, byte[] datos) =>
        usuario.PutAsync($"fotos/{id}", new ByteArrayContent(datos)
        {
            Headers = { ContentType = new MediaTypeHeaderValue("application/octet-stream") },
        });

    private static Task<HttpResponseMessage> Llego(HttpClient usuario, Guid encargo, Guid linea) =>
        usuario.PutAsync($"encargos/{encargo}/lineas/{linea}/llego", null);

    private static async Task<RespuestaDeCola> Cola(HttpClient usuario, Guid id, JsonObject datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo = "encargo", datos } })));

    private static async Task Apagar(HttpClient dueno) =>
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = false }));

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class EncargosEnMemoria(EnMemoria almacen) : EncargosPruebas(almacen), IClassFixture<EnMemoria>;

public class EncargosEnPostgres(EnPostgres almacen) : EncargosPruebas(almacen), IClassFixture<EnPostgres>;
