using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class ProveedoresPruebas(IAlmacen almacen)
{
    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_los_Proveedores_de_cada_Negocio_por_nombre_y_los_corrige()
    {
        var (uno, otro) = (await CrearNegocio(), await CrearNegocio());
        var socio = new Proveedor(uno, Guid.NewGuid(), "PriceSmart socio", "", "");
        var empresas = new Proveedor(uno, Guid.NewGuid(), "PriceSmart empresas", "2222-0000", "Pedir factura");
        await _repositorio.GuardarProveedor(socio);
        await _repositorio.GuardarProveedor(empresas);
        await _repositorio.GuardarProveedor(socio with { NegocioId = otro, Nombre = "De otro Negocio" });

        await _repositorio.GuardarProveedor(socio with { Nota = "Llevar carné" });

        Assert.Equal([empresas, socio with { Nota = "Llevar carné" }], await _repositorio.Proveedores(uno));
        Assert.Equal("De otro Negocio", Assert.Single(await _repositorio.Proveedores(otro)).Nombre);
    }

    [Fact]
    public async Task Un_Producto_tiene_varios_Proveedores_y_uno_habitual()
    {
        var negocio = await CrearNegocio();
        var arroz = await CrearProducto(negocio);
        var (empresas, socio) = (await CrearProveedor(negocio), await CrearProveedor(negocio));

        await _repositorio.AgregarProveedorDeProducto(negocio, arroz, empresas);
        await _repositorio.AgregarProveedorDeProducto(negocio, arroz, socio);
        await _repositorio.AgregarProveedorDeProducto(negocio, arroz, socio);
        Assert.Equal([(empresas, true), (socio, false)], await Habituales(negocio, empresas, socio));

        await _repositorio.PonerProveedorHabitual(negocio, arroz, socio);
        Assert.Equal([(empresas, false), (socio, true)], await Habituales(negocio, empresas, socio));
        Assert.Empty(await _repositorio.ProveedoresDeProductos(await CrearNegocio()));
    }

    [Fact]
    public async Task Poner_habitual_a_un_Proveedor_nuevo_lo_agrega_al_Producto()
    {
        var negocio = await CrearNegocio();
        var arroz = await CrearProducto(negocio);
        var mayoreo = await CrearProveedor(negocio);

        await _repositorio.PonerProveedorHabitual(negocio, arroz, mayoreo);

        Assert.Equal([new(arroz, mayoreo, true, null, null)], await _repositorio.ProveedoresDeProductos(negocio));
    }

    private async Task<(Guid, bool)[]> Habituales(Guid negocio, params Guid[] enOrden) =>
        [.. (await _repositorio.ProveedoresDeProductos(negocio))
            .OrderBy(p => Array.IndexOf(enOrden, p.ProveedorId)).Select(p => (p.ProveedorId, p.Habitual))];

    private async Task<Guid> CrearNegocio()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        await _repositorio.CrearNegocio(negocio, []);
        return negocio.Id;
    }

    private async Task<Guid> CrearProducto(Guid negocio)
    {
        var producto = new Producto(negocio, Guid.NewGuid(), "Arroz", 58m);
        await _repositorio.CrearProducto(producto);
        return producto.Id;
    }

    private async Task<Guid> CrearProveedor(Guid negocio)
    {
        var proveedor = new Proveedor(negocio, Guid.NewGuid(), "Mayoreo", "", "");
        await _repositorio.GuardarProveedor(proveedor);
        return proveedor.Id;
    }
}

public class ProveedoresEnMemoria(EnMemoria almacen) : ProveedoresPruebas(almacen), IClassFixture<EnMemoria>;

public class ProveedoresEnPostgres(EnPostgres almacen) : ProveedoresPruebas(almacen), IClassFixture<EnPostgres>;
