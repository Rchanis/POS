namespace Pos.Pruebas.Api;

public class ProductosPruebas(EnMemoria almacen) : IClassFixture<EnMemoria>, IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record Leido(Guid Id, string Nombre, string Precio);

    [Fact]
    public async Task Bajan_a_todos_los_Usuarios_con_el_precio_como_texto()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        var (_, deOtro, _) = await _servidor.NuevoNegocio();
        var arroz = new Producto(id, Guid.NewGuid(), "Arroz 10 lb", 58.50m);
        await _servidor.Repositorio.CrearProducto(arroz);

        foreach (var usuario in new[] { dueno, cajero })
            Assert.Equal([new(arroz.Id, "Arroz 10 lb", "58.50")],
                await Servidor.Leer<Leido[]>(await usuario.GetAsync("productos")));
        Assert.Empty(await Servidor.Leer<Leido[]>(await deOtro.GetAsync("productos")));
    }

    public void Dispose() => _servidor.Dispose();
}
