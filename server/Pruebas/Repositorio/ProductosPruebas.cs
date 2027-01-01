using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class ProductosPruebas(IAlmacen almacen)
{
    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_los_Productos_de_cada_Negocio_por_nombre()
    {
        var (uno, otro) = (await CrearNegocio(), await CrearNegocio());
        var leche = new Producto(uno, Guid.NewGuid(), "Leche en polvo", 162.50m);
        var cafe = new Producto(uno, Guid.NewGuid(), "Café molido", 150m);

        await _repositorio.CrearProducto(leche);
        await _repositorio.CrearProducto(cafe);

        Assert.Equal([cafe, leche], await _repositorio.Productos(uno));
        Assert.Empty(await _repositorio.Productos(otro));
    }

    [Fact]
    public async Task Crear_dos_veces_el_mismo_Producto_deja_el_primero()
    {
        var producto = new Producto(await CrearNegocio(), Guid.NewGuid(), "Arroz", 58m);

        await _repositorio.CrearProducto(producto);
        await _repositorio.CrearProducto(producto with { Precio = 1m });

        Assert.Equal([producto], await _repositorio.Productos(producto.NegocioId));
    }

    private async Task<Guid> CrearNegocio()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        await _repositorio.CrearNegocio(negocio, []);
        return negocio.Id;
    }
}

public class ProductosEnMemoria(EnMemoria almacen) : ProductosPruebas(almacen), IClassFixture<EnMemoria>;

public class ProductosEnPostgres(EnPostgres almacen) : ProductosPruebas(almacen), IClassFixture<EnPostgres>;
