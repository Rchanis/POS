using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class CodigosPruebas(IAlmacen almacen)
{
    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Un_Producto_tiene_un_codigo_por_Proveedor_y_conserva_los_ceros()
    {
        var n = await Nuevo();

        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Socio, "000123");
        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Mayoreo, "AR-10");
        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Mayoreo, "AR-11");

        var codigos = await _repositorio.CodigosDeProductos(n.Id);
        Assert.Equal([n.Arroz], codigos.Keys);
        Assert.Equal(
            new HashSet<CodigoEnProveedor> { new(n.Socio, "000123"), new(n.Mayoreo, "AR-11") }, codigos[n.Arroz].ToHashSet());
        Assert.Empty(await _repositorio.CodigosDeProductos((await Nuevo()).Id));
    }

    [Fact]
    public async Task Poner_el_codigo_agrega_al_Proveedor_y_quitarlo_lo_deja()
    {
        var n = await Nuevo();

        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Socio, null);
        Assert.Empty(await _repositorio.ProveedoresDeProductos(n.Id));

        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Socio, "000123");
        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Socio, null);

        Assert.Empty(await _repositorio.CodigosDeProductos(n.Id));
        Assert.Equal([new(n.Arroz, n.Socio, true, null, null)], await _repositorio.ProveedoresDeProductos(n.Id));
    }

    [Fact]
    public async Task Dos_Productos_pueden_tener_el_mismo_codigo_en_el_mismo_Proveedor()
    {
        var n = await Nuevo();

        await _repositorio.PonerCodigoDeProducto(n.Id, n.Arroz, n.Socio, "000123");
        await _repositorio.PonerCodigoDeProducto(n.Id, n.Cafe, n.Socio, "000123");

        Assert.Equal(2, (await _repositorio.CodigosDeProductos(n.Id)).Count);
    }

    [Fact]
    public async Task Una_linea_descrita_guarda_sus_codigos_en_el_orden_en_que_se_pusieron()
    {
        var n = await Nuevo();
        var silla = Linea("Silla") with { Codigos = [new(n.Socio, "000777")] };
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, DateTime.UtcNow, [silla, Linea("Mesa")]);
        await _repositorio.CrearEncargo(encargo, soloSiEstaEncendida: false);

        Assert.True(await _repositorio.PonerCodigoDeLinea(n.Id, encargo.Id, silla.Id, n.Mayoreo, "S-1"));
        Assert.True(await _repositorio.PonerCodigoDeLinea(n.Id, encargo.Id, silla.Id, n.Socio, "000778"));
        // Lo demás que cambia en la línea no los pierde.
        await _repositorio.MarcarLlego(n.Id, encargo.Id, silla.Id);

        var lineas = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas;
        Assert.Equal([new(n.Socio, "000778"), new(n.Mayoreo, "S-1")], lineas[0].Codigos);
        Assert.Empty(lineas[1].Codigos);

        Assert.True(await _repositorio.PonerCodigoDeLinea(n.Id, encargo.Id, silla.Id, n.Socio, null));
        Assert.Equal([new(n.Mayoreo, "S-1")], Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0].Codigos);
    }

    [Fact]
    public async Task Solo_le_pone_codigo_a_una_linea_que_existe_y_no_es_Producto()
    {
        var n = await Nuevo();
        var arroz = Linea("Arroz") with { ProductoId = n.Arroz };
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, DateTime.UtcNow, [arroz]);
        await _repositorio.CrearEncargo(encargo, soloSiEstaEncendida: false);

        Assert.False(await _repositorio.PonerCodigoDeLinea(n.Id, encargo.Id, arroz.Id, n.Socio, "1"));
        Assert.False(await _repositorio.PonerCodigoDeLinea(n.Id, encargo.Id, Guid.NewGuid(), n.Socio, "1"));
        Assert.False(await _repositorio.PonerCodigoDeLinea((await Nuevo()).Id, encargo.Id, arroz.Id, n.Socio, "1"));
    }

    private static LineaDeEncargo Linea(string descripcion) =>
        new(Guid.NewGuid(), null, descripcion, 1m, 100m, null, null, null, EstadoDeLinea.Pendiente);

    private record DatosDeNegocio(Guid Id, Guid Dueno, Guid Cliente, Guid Arroz, Guid Cafe, Guid Socio, Guid Mayoreo);

    private async Task<DatosDeNegocio> Nuevo()
    {
        var id = Guid.NewGuid();
        var dueno = new Usuario(id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(new(id, "Tienda Ñandú"), [dueno]);
        var cliente = new Cliente(id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        var (arroz, cafe) = (new Producto(id, Guid.NewGuid(), "Arroz", 58m), new Producto(id, Guid.NewGuid(), "Café", 150m));
        await _repositorio.CrearProducto(arroz);
        await _repositorio.CrearProducto(cafe);
        var socio = new Proveedor(id, Guid.NewGuid(), "PriceSmart socio", "", "");
        var mayoreo = new Proveedor(id, Guid.NewGuid(), "Mayoreo", "", "");
        await _repositorio.GuardarProveedor(socio);
        await _repositorio.GuardarProveedor(mayoreo);
        return new(id, dueno.Id, cliente.Id, arroz.Id, cafe.Id, socio.Id, mayoreo.Id);
    }
}

public class CodigosEnMemoria(EnMemoria almacen) : CodigosPruebas(almacen), IClassFixture<EnMemoria>;

public class CodigosEnPostgres(EnPostgres almacen) : CodigosPruebas(almacen), IClassFixture<EnPostgres>;
