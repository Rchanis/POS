using System.Net;
using System.Net.Http.Json;

namespace Pos.Pruebas.Api;

public abstract class ListaDeComprasPruebas(IAlmacen almacen) : IDisposable
{
    private static readonly DateTime Ayer = new(2026, 12, 30, 18, 0, 0, DateTimeKind.Utc);

    private readonly Servidor _servidor = new(almacen);

    private record Lista(
        LineaLeida[] Lineas, DeProducto[] DeProductos, ProveedorLeido[] Proveedores,
        Dictionary<Guid, string> Existencias, Dictionary<Guid, string> Minimos);
    private record LineaLeida(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, MarcaLeida? Marca, DateTime? MarcaEn, Guid? ProveedorId,
        PlanLeido? DeLaTienda);
    private record MarcaLeida(string Estado, string? Cantidad, Guid? ProveedorId, string? Precio);
    private record PlanLeido(string? Cantidad, bool Agregado);
    private record DeProducto(Guid ProductoId, Guid ProveedorId, bool Habitual);
    private record ProveedorLeido(Guid Id, string Nombre);
    private record EncargoLeido(Guid Id, LineaDeEncargoLeida[] Lineas);
    private record LineaDeEncargoLeida(Guid Id, string Estado, string Precio);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record Estado(string Funcion, bool Encendida, MotivoLeido? Motivo);
    private record MotivoLeido(string Codigo, int Cantidad);

    [Fact]
    public async Task El_Dueno_baja_de_una_vez_lo_que_necesita_para_la_lista()
    {
        var t = await Nuevo();
        await t.Dueno.PutAsync($"productos/{t.Arroz}/proveedores/{t.Socio}", null);
        await Bien(await t.Dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-30",
            deQuien = "",
            nota = "",
            proveedorId = t.Socio,
            lineas = new[] { new { productoId = t.Arroz, cantidad = "2", costo = "48" } },
        }));
        await Bien(await t.Dueno.PutAsJsonAsync($"productos/{t.Arroz}/minimo", new { minimo = "4" }));

        var quedo = await Servidor.Leer<LineaLeida>(
            await Cambiar(t, new { productoId = t.Arroz, deLaTienda = new { cantidad = "6", agregado = false }, proveedorId = t.Socio }));

        var lista = await Leer(t);
        Assert.Equal((6m, false, t.Socio, null),
            (decimal.Parse(quedo.DeLaTienda!.Cantidad!), quedo.DeLaTienda.Agregado, quedo.ProveedorId, quedo.Marca));
        Assert.Equal(6m, decimal.Parse(Assert.Single(lista.Lineas).DeLaTienda!.Cantidad!));
        Assert.Equal(2m, decimal.Parse(lista.Existencias[t.Arroz]));
        Assert.Equal(4m, decimal.Parse(lista.Minimos[t.Arroz]));
        Assert.Equal([new(t.Arroz, t.Socio, true)], lista.DeProductos);
        Assert.Equal(["PriceSmart socio"], lista.Proveedores.Select(p => p.Nombre));
    }

    [Fact]
    public async Task Lo_comprado_para_un_Encargo_le_sale_al_Cajero_en_camino_sin_el_precio_pagado()
    {
        var t = await Nuevo();
        var (encargo, linea) = await Encargar(t);

        await Bien(await Cambiar(t, new { encargoId = encargo, lineaId = linea, marca = new { estado = "comprado", precio = "777.77" } }));

        Assert.Equal("comprado", await EstadoDe(t, linea));
        Assert.DoesNotContain("777.77", await t.Cajero.GetStringAsync("encargos"));
        await Bien(await Cambiar(t, new { encargoId = encargo, lineaId = linea, marca = new { estado = "porComprar" } }));
        Assert.Equal("pendiente", await EstadoDe(t, linea));
    }

    [Fact]
    public async Task El_Cajero_no_ve_ni_cambia_la_lista_ni_el_Minimo()
    {
        var t = await Nuevo();
        var marcar = Comprar(t.Arroz);

        var ver = await t.Cajero.GetAsync("lista-de-compras");
        var cambiar = await t.Cajero.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}", marcar);
        var minimo = await t.Cajero.PutAsJsonAsync($"productos/{t.Arroz}/minimo", new { minimo = "4" });
        var cola = await Subir(t.Cajero, Guid.NewGuid(), marcar);

        foreach (var respuesta in new[] { ver, cambiar, minimo })
            Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));
        Assert.Equal("solo_dueno", cola);
        Assert.Empty((await Leer(t)).Lineas);
    }

    [Fact]
    public async Task Subir_dos_veces_la_misma_marca_de_la_cola_no_duplica()
    {
        var t = await Nuevo();
        var (operacion, marcar) = (Guid.NewGuid(), Comprar(t.Arroz));

        Assert.Null(await Subir(t.Dueno, operacion, marcar));
        Assert.Null(await Subir(t.Dueno, operacion, marcar));

        Assert.Equal("comprado", Assert.Single((await Leer(t)).Lineas).Marca!.Estado);
        Assert.Equal(new MotivoLeido("cosas_compradas", 1), await MotivoDeCompras(t));
    }

    [Fact]
    public async Task Las_marcas_de_la_cola_quedan_en_la_ultima_y_no_deshacen_una_mas_nueva()
    {
        var t = await Nuevo();
        foreach (var (minuto, estado) in new[] { (1, "comprado"), (2, "porComprar"), (3, "comprado") })
            Assert.Null(await Subir(t.Dueno, Guid.NewGuid(), Marcar(t.Arroz, estado, minuto)));
        Assert.Equal("comprado", Assert.Single((await Leer(t)).Lineas).Marca!.Estado);

        await Bien(await Cambiar(t, Marcar(t.Arroz, "noHabia", 30)));
        Assert.Null(await Subir(t.Dueno, Guid.NewGuid(), Marcar(t.Arroz, "porComprar", 20)));
        Assert.Equal("cambio_mas_nuevo", await Subir(t.Dueno, Guid.NewGuid(), Marcar(t.Arroz, "comprado", 20)));

        Assert.Equal("noHabia", Assert.Single((await Leer(t)).Lineas).Marca!.Estado);
    }

    [Fact]
    public async Task Un_precio_pagado_que_perdio_contra_uno_mas_nuevo_se_rechaza()
    {
        var t = await Nuevo();
        object Precio(string precio, int minuto) => new
        {
            en = Ayer.AddMinutes(minuto),
            productoId = t.Arroz,
            marca = new { estado = "comprado", cantidad = "6", precio },
        };
        await Bien(await Cambiar(t, Precio("70", 30)));

        Assert.Equal("otro_precio_mas_nuevo", await Subir(t.Dueno, Guid.NewGuid(), Precio("66.95", 20)));

        Assert.Equal(70m, decimal.Parse(Assert.Single((await Leer(t)).Lineas).Marca!.Precio!));
    }

    [Fact]
    public async Task Compras_no_se_apaga_con_cosas_compradas_y_dice_cuantas()
    {
        var t = await Nuevo();
        await Bien(await Cambiar(t, Comprar(t.Arroz)));

        var apagar = await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false });

        Assert.Equal((HttpStatusCode.Conflict, "no_se_puede_apagar"), (apagar.StatusCode, await Servidor.Codigo(apagar)));
        Assert.Equal(new MotivoLeido("cosas_compradas", 1), await MotivoDeCompras(t));
        await Bien(await Cambiar(t, Marcar(t.Arroz, "noHabia", 30)));
        await Bien(await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false }));
    }

    [Fact]
    public async Task Con_Compras_apagada_lo_nuevo_se_rechaza_y_lo_de_la_cola_se_guarda()
    {
        var t = await Nuevo();
        await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false });

        var ver = await t.Dueno.GetAsync("lista-de-compras");
        var cambiar = await Cambiar(t, Comprar(t.Arroz));

        Assert.Equal("funcion_apagada", await Servidor.Codigo(ver));
        Assert.Equal("funcion_apagada", await Servidor.Codigo(cambiar));
        Assert.Null(await Subir(t.Dueno, Guid.NewGuid(), Comprar(t.Arroz)));
        await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = true });
        Assert.Equal("comprado", Assert.Single((await Leer(t)).Lineas).Marca!.Estado);
    }

    [Fact]
    public async Task Rechaza_cambios_que_no_sirven()
    {
        var t = await Nuevo();
        var (encargo, linea) = await Encargar(t);
        object[] malos =
        [
            new { marca = new { estado = "noHabia" } },
            new { productoId = t.Arroz },
            new { productoId = t.Arroz, encargoId = encargo, lineaId = linea, marca = new { estado = "noHabia" } },
            new { encargoId = encargo, marca = new { estado = "noHabia" } },
            new { productoId = t.Arroz, marca = new { estado = "comprado" } },
            new { productoId = t.Arroz, marca = new { estado = "comprado", cantidad = "0" } },
            new { productoId = t.Arroz, marca = new { estado = "comprado", cantidad = "1.0001" } },
            new { productoId = t.Arroz, marca = new { estado = "comprado", cantidad = "1", precio = "0" } },
            new { productoId = t.Arroz, marca = new { estado = "comprado", cantidad = "1", precio = "1.005" } },
            new { productoId = t.Arroz, marca = new { estado = "noHabia", precio = "1" } },
            new { productoId = t.Arroz, deLaTienda = new { cantidad = "-1", agregado = true } },
            // La Cantidad de un Encargo no se cambia.
            new { encargoId = encargo, lineaId = linea, marca = new { estado = "comprado", cantidad = "9" } },
            new { encargoId = encargo, lineaId = linea, deLaTienda = new { cantidad = "9", agregado = false } },
        ];

        foreach (var malo in malos)
        {
            var respuesta = await Cambiar(t, malo);
            Assert.Equal((HttpStatusCode.BadRequest, "datos_invalidos"), (respuesta.StatusCode, await Servidor.Codigo(respuesta)));
        }
        foreach (var (codigo, ajeno) in new (string, object)[]
                 {
                     ("producto_desconocido", Comprar(Guid.NewGuid())),
                     ("linea_desconocida", new { encargoId = encargo, lineaId = Guid.NewGuid(), marca = new { estado = "comprado" } }),
                     ("proveedor_desconocido", new { productoId = t.Arroz, proveedorId = Guid.NewGuid() }),
                 })
            Assert.Equal(codigo, await Servidor.Codigo(await Cambiar(t, ajeno)));
        Assert.Empty((await Leer(t)).Lineas);
        Assert.Equal("pendiente", await EstadoDe(t, linea));
    }

    [Fact]
    public async Task El_Minimo_se_pone_y_se_quita_sin_Compras_y_no_acepta_negativos()
    {
        var t = await Nuevo();
        var ruta = $"productos/{t.Arroz}/minimo";

        Assert.Equal(HttpStatusCode.BadRequest, (await t.Dueno.PutAsJsonAsync(ruta, new { minimo = "-1" })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound,
            (await t.Dueno.PutAsJsonAsync($"productos/{Guid.NewGuid()}/minimo", new { minimo = "1" })).StatusCode);
        await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = false });
        await Bien(await t.Dueno.PutAsJsonAsync(ruta, new { minimo = "0" }));
        await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida = true });
        Assert.Equal([t.Arroz], (await Leer(t)).Minimos.Keys);

        await Bien(await t.Dueno.PutAsJsonAsync(ruta, new { minimo = (string?)null }));
        Assert.Empty((await Leer(t)).Minimos);
    }

    public void Dispose() => _servidor.Dispose();

    private record Tienda(HttpClient Dueno, HttpClient Cajero, Guid Arroz, Guid Cliente, Guid Socio);

    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        foreach (var funcion in new[] { "encargos", "compras" })
            await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion, encendida = true }));
        var (arroz, cliente, socio) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await _servidor.Repositorio.CrearProducto(new(id, arroz, "Arroz 10 lb", 58m));
        await _servidor.Repositorio.CrearCliente(new(id, cliente, "Marta", "5555-0101"), false);
        await _servidor.Repositorio.GuardarProveedor(new(id, socio, "PriceSmart socio", "", ""));
        return new(dueno, cajero, arroz, cliente, socio);
    }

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

    private static object Comprar(Guid producto) => Marcar(producto, "comprado", 0);

    private static object Marcar(Guid producto, string estado, int minuto) => new
    {
        en = Ayer.AddMinutes(minuto),
        productoId = producto,
        marca = new { estado, cantidad = estado == "comprado" ? "6" : null },
    };

    /// <summary>Por la ruta. Lleva la hora de Ayer si no trae otra.</summary>
    private static Task<HttpResponseMessage> Cambiar(Tienda t, object cambio)
    {
        var datos = System.Text.Json.JsonSerializer.SerializeToNode(cambio)!.AsObject();
        datos.TryAdd("en", Ayer);
        return t.Dueno.PutAsJsonAsync($"lista-de-compras/cambios/{Guid.NewGuid()}", datos);
    }

    private static async Task<string?> Subir(HttpClient usuario, Guid id, object datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo = "lista_de_compras", datos } }))).Rechazo;

    private static async Task<Lista> Leer(Tienda t) => await Servidor.Leer<Lista>(await t.Dueno.GetAsync("lista-de-compras"));

    private static async Task<string> EstadoDe(Tienda t, Guid linea) =>
        (await Servidor.Leer<EncargoLeido[]>(await t.Cajero.GetAsync("encargos")))
        .SelectMany(e => e.Lineas).Single(l => l.Id == linea).Estado;

    private static async Task<MotivoLeido?> MotivoDeCompras(Tienda t) =>
        (await Servidor.Leer<Estado[]>(await t.Dueno.GetAsync("funciones"))).Single(e => e.Funcion == "compras").Motivo;

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, $"{respuesta.StatusCode}: {await respuesta.Content.ReadAsStringAsync()}");
}

public class ListaDeComprasEnMemoria(EnMemoria almacen) : ListaDeComprasPruebas(almacen), IClassFixture<EnMemoria>;

public class ListaDeComprasEnPostgres(EnPostgres almacen) : ListaDeComprasPruebas(almacen), IClassFixture<EnPostgres>;
