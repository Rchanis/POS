using System.Net;
using System.Net.Http.Json;

namespace Pos.Pruebas.Api;

public abstract class ProveedoresPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record Leido(Guid Id, string Nombre, string Telefono, string Nota);
    private record DeProducto(Guid ProductoId, Guid ProveedorId, bool Habitual, string? UltimoPrecio, string? UltimoPrecioFecha);

    [Fact]
    public async Task El_Dueno_crea_y_corrige_un_Proveedor()
    {
        var (_, dueno, _) = await NegocioConCompras();
        var id = Guid.NewGuid();

        await Guardar(dueno, id, " PriceSmart socio ", "2222-0000", "");
        await Guardar(dueno, id, "PriceSmart socio", "2222-0001", "Llevar carné");

        Assert.Equal([new(id, "PriceSmart socio", "2222-0001", "Llevar carné")],
            await Servidor.Leer<Leido[]>(await dueno.GetAsync("proveedores")));
    }

    [Fact]
    public async Task Un_Proveedor_necesita_nombre()
    {
        var (_, dueno, _) = await NegocioConCompras();

        var respuesta = await Poner(dueno, Guid.NewGuid(), "  ");

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
        Assert.Equal("falta_nombre", await Servidor.Codigo(respuesta));
    }

    [Fact]
    public async Task Un_Producto_tiene_varios_Proveedores_y_uno_habitual()
    {
        var (negocio, dueno, _) = await NegocioConCompras();
        var arroz = await CrearProducto(negocio);
        var (empresas, socio) = (Guid.NewGuid(), Guid.NewGuid());
        await Guardar(dueno, empresas, "PriceSmart empresas");
        await Guardar(dueno, socio, "PriceSmart socio");

        await Bien(dueno.PutAsync($"productos/{arroz}/proveedores/{empresas}", null));
        await Bien(dueno.PutAsync($"productos/{arroz}/proveedores/{socio}", null));
        await Bien(dueno.PutAsJsonAsync($"productos/{arroz}/proveedor-habitual", new { proveedorId = socio }));

        var suyos = await Servidor.Leer<DeProducto[]>(await dueno.GetAsync("productos/proveedores"));
        Assert.Equal(
            [new(arroz, empresas, false, null, null), new(arroz, socio, true, null, null)],
            suyos.OrderBy(p => p.Habitual));
    }

    [Fact]
    public async Task No_acepta_un_Producto_ni_un_Proveedor_de_otro_Negocio()
    {
        var (negocio, dueno, _) = await NegocioConCompras();
        var (otro, otroDueno, _) = await NegocioConCompras();
        var (mio, ajeno) = (await CrearProducto(negocio), await CrearProducto(otro));
        var (proveedor, proveedorAjeno) = (Guid.NewGuid(), Guid.NewGuid());
        await Guardar(dueno, proveedor, "Mayoreo");
        await Guardar(otroDueno, proveedorAjeno, "Mayoreo");

        foreach (var (producto, de, codigo) in new[]
                 { (ajeno, proveedor, "producto_desconocido"), (mio, proveedorAjeno, "proveedor_desconocido") })
            foreach (var respuesta in new[]
                     {
                     await dueno.PutAsync($"productos/{producto}/proveedores/{de}", null),
                     await dueno.PutAsJsonAsync($"productos/{producto}/proveedor-habitual", new { proveedorId = de }),
                 })
            {
                Assert.Equal(HttpStatusCode.NotFound, respuesta.StatusCode);
                Assert.Equal(codigo, await Servidor.Codigo(respuesta));
            }
    }

    [Fact]
    public async Task El_Cajero_no_entra_a_ninguna_ruta_de_Proveedores()
    {
        var (negocio, _, cajero) = await NegocioConCompras();

        foreach (var respuesta in await Todas(cajero, await CrearProducto(negocio)))
        {
            Assert.Equal(HttpStatusCode.Forbidden, respuesta.StatusCode);
            Assert.Equal("solo_dueno", await Servidor.Codigo(respuesta));
        }
    }

    [Fact]
    public async Task Con_Compras_apagada_no_hay_rutas_de_Proveedores_y_al_encenderla_vuelven()
    {
        var (negocio, dueno, _) = await NegocioConCompras();
        var arroz = await CrearProducto(negocio);
        var mayoreo = Guid.NewGuid();
        await Guardar(dueno, mayoreo, "Mayoreo");
        await Bien(dueno.PutAsync($"productos/{arroz}/proveedores/{mayoreo}", null));

        await Compras(dueno, false);
        foreach (var respuesta in await Todas(dueno, arroz))
            Assert.Equal("funcion_apagada", await Servidor.Codigo(respuesta));

        await Compras(dueno, true);
        Assert.Equal(mayoreo, Assert.Single(await Servidor.Leer<Leido[]>(await dueno.GetAsync("proveedores"))).Id);
        Assert.Single(await Servidor.Leer<DeProducto[]>(await dueno.GetAsync("productos/proveedores")));
    }

    public void Dispose() => _servidor.Dispose();

    private async Task<(Guid Id, HttpClient Dueno, HttpClient Cajero)> NegocioConCompras()
    {
        var negocio = await _servidor.NuevoNegocio();
        await Compras(negocio.Dueno, true);
        return negocio;
    }

    private async Task<Guid> CrearProducto(Guid negocio)
    {
        var producto = new Producto(negocio, Guid.NewGuid(), "Arroz 10 lb", 58m);
        await _servidor.Repositorio.CrearProducto(producto);
        return producto.Id;
    }

    private static async Task<HttpResponseMessage[]> Todas(HttpClient usuario, Guid producto) =>
    [
        await usuario.GetAsync("proveedores"),
        await Poner(usuario, Guid.NewGuid(), "Mayoreo"),
        await usuario.GetAsync("productos/proveedores"),
        await usuario.PutAsync($"productos/{producto}/proveedores/{Guid.NewGuid()}", null),
        await usuario.PutAsJsonAsync($"productos/{producto}/proveedor-habitual", new { proveedorId = Guid.NewGuid() }),
    ];

    private static Task<HttpResponseMessage> Poner(
        HttpClient usuario, Guid id, string nombre, string telefono = "", string nota = "") =>
        usuario.PutAsJsonAsync($"proveedores/{id}", new { nombre, telefono, nota });

    private static Task Guardar(HttpClient usuario, Guid id, string nombre, string telefono = "", string nota = "") =>
        Bien(Poner(usuario, id, nombre, telefono, nota));

    private static Task Compras(HttpClient dueno, bool encendida) =>
        Bien(dueno.PutAsJsonAsync("funciones", new { funcion = "compras", encendida }));

    private static async Task Bien(Task<HttpResponseMessage> respuesta) =>
        Assert.Equal(HttpStatusCode.OK, (await respuesta).StatusCode);
}

public class ProveedoresEnMemoria(EnMemoria almacen) : ProveedoresPruebas(almacen), IClassFixture<EnMemoria>;

public class ProveedoresEnPostgres(EnPostgres almacen) : ProveedoresPruebas(almacen), IClassFixture<EnPostgres>;
