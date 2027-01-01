using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class EntradasPruebas(IAlmacen almacen)
{
    private static readonly DateOnly Lunes = new(2026, 12, 28);

    private readonly IRepositorio _repositorio = almacen.Repositorio;
    private readonly Guid _dueno = Guid.NewGuid();

    [Fact]
    public async Task Una_Entrada_sube_Existencias_y_promedia_el_Costo()
    {
        var (negocio, arroz) = (await CrearNegocio(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        Assert.Empty(await _repositorio.Existencias(negocio));

        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 2m, 10m, null)));
        Assert.Equal([new(arroz, 2m, 10m)], await _repositorio.Existencias(negocio));

        // (2 × 10 + 1 × 11) ÷ 3
        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 1m, 11m, null)));
        Assert.Equal([new(arroz, 3m, 10.3333m)], await _repositorio.Existencias(negocio));
        Assert.Empty(await _repositorio.Existencias(await CrearNegocio()));
    }

    [Fact]
    public async Task El_mismo_Producto_en_dos_lineas_cuenta_las_dos()
    {
        var (negocio, queso) = (await CrearNegocio(), Guid.NewGuid());
        await CrearProducto(negocio, queso);

        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes,
            new LineaDeEntrada(queso, 1.125m, 40m, null), new LineaDeEntrada(queso, 0.375m, 60m, null)));

        // (1.125 × 40 + 0.375 × 60) ÷ 1.5
        Assert.Equal([new(queso, 1.5m, 45m)], await _repositorio.Existencias(negocio));
    }

    [Fact]
    public async Task Repetir_una_Entrada_no_cambia_nada()
    {
        var (negocio, arroz) = (await CrearNegocio(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        var entrada = Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 2m, 10m, null));

        Assert.True(await _repositorio.RegistrarEntrada(entrada));
        Assert.False(await _repositorio.RegistrarEntrada(entrada));

        Assert.Equal([new(arroz, 2m, 10m)], await _repositorio.Existencias(negocio));
        Assert.Single(await _repositorio.Entradas(negocio, 50));
    }

    [Fact]
    public async Task Entradas_a_la_vez_suman_todas_y_la_repetida_una_sola_vez()
    {
        var negocio = await CrearNegocio();
        var (arroz, cafe) = (Guid.NewGuid(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        await CrearProducto(negocio, cafe);
        var mayoreo = await CrearProveedor(negocio, "Mayoreo");
        // La mitad nombra los Productos en el otro orden, para que un bloqueo cruzado se note.
        var entradas = Enumerable.Range(0, 20).Select(i => Nueva(negocio, Lunes.AddDays(-i),
            new LineaDeEntrada(i % 2 == 0 ? arroz : cafe, 1m, 10m + i, mayoreo),
            new LineaDeEntrada(i % 2 == 0 ? cafe : arroz, 1m, 10m + i, mayoreo))).ToArray();

        var nuevas = await Task.WhenAll(entradas.Concat(entradas)
            .Select(e => Task.Run(() => _repositorio.RegistrarEntrada(e))));

        Assert.Equal(20, nuevas.Count(n => n));
        Assert.All(await _repositorio.Existencias(negocio), e => Assert.Equal(20m, e.Cantidad));
        // El promedio de 10 a 29; cada paso redondea a 4 decimales.
        Assert.All(await _repositorio.Existencias(negocio), e => Assert.InRange(e.Costo!.Value, 19.499m, 19.501m));
        Assert.All(await _repositorio.ProveedoresDeProductos(negocio), p => Assert.Equal((10m, Lunes), (p.UltimoPrecio, p.UltimoPrecioFecha)));
    }

    [Fact]
    public async Task El_ultimo_precio_de_cada_Proveedor_es_el_de_la_fecha_mas_nueva()
    {
        var (negocio, arroz) = (await CrearNegocio(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        var empresas = await CrearProveedor(negocio, "PriceSmart empresas");
        var socio = await CrearProveedor(negocio, "PriceSmart socio");

        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 1m, 64m, empresas)));
        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 1m, 66.95m, socio)));
        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes.AddDays(-7), new LineaDeEntrada(arroz, 1m, 50m, socio)));
        Assert.Equal([(empresas, true, 64m, Lunes), (socio, false, 66.95m, Lunes)], await Precios(negocio, empresas));

        // El mismo día manda la última que se guardó.
        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 1m, 65m, empresas)));
        await _repositorio.RegistrarEntrada(Nueva(negocio, Lunes.AddDays(1), new LineaDeEntrada(arroz, 1m, 70m, socio)));
        Assert.Equal([(empresas, true, 65m, Lunes), (socio, false, 70m, Lunes.AddDays(1))], await Precios(negocio, empresas));
    }

    [Fact]
    public async Task Una_Entrada_que_falla_no_deja_nada_guardado()
    {
        var (negocio, arroz) = (await CrearNegocio(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        var mayoreo = await CrearProveedor(negocio, "Mayoreo");
        var deOtro = Guid.NewGuid();
        await CrearProducto(await CrearNegocio(), deOtro);

        await Assert.ThrowsAnyAsync<Exception>(() => _repositorio.RegistrarEntrada(Nueva(negocio, Lunes,
            new LineaDeEntrada(arroz, 1m, 10m, mayoreo), new LineaDeEntrada(deOtro, 1m, 10m, mayoreo))));

        Assert.Empty(await _repositorio.Entradas(negocio, 50));
        Assert.Empty(await _repositorio.Existencias(negocio));
        Assert.Empty(await _repositorio.ProveedoresDeProductos(negocio));
    }

    [Fact]
    public async Task Devuelve_las_Entradas_mas_nuevas_primero_con_sus_lineas_en_orden()
    {
        var negocio = await CrearNegocio();
        var (arroz, cafe) = (Guid.NewGuid(), Guid.NewGuid());
        await CrearProducto(negocio, arroz);
        await CrearProducto(negocio, cafe);
        var vieja = Nueva(negocio, Lunes.AddDays(-2), new LineaDeEntrada(arroz, 1m, 10m, null));
        var primera = Nueva(negocio, Lunes, new LineaDeEntrada(cafe, 1m, 10m, null), new LineaDeEntrada(arroz, 2.5m, 8.25m, null));
        var segunda = Nueva(negocio, Lunes, new LineaDeEntrada(arroz, 3m, 10m, null)) with { DeQuien = "Don Chepe", Nota = "Fiada" };
        foreach (var entrada in new[] { primera, segunda, vieja }) await _repositorio.RegistrarEntrada(entrada);

        var todas = await _repositorio.Entradas(negocio, 50);

        Assert.Equal([segunda.Id, primera.Id, vieja.Id], todas.Select(e => e.Id));
        Assert.Equal(primera.Lineas, todas[1].Lineas);
        Assert.Equal(("Don Chepe", "Fiada", _dueno, Lunes),
            (todas[0].DeQuien, todas[0].Nota, todas[0].UsuarioId, todas[0].Fecha));
        Assert.Equal([segunda.Id, primera.Id], (await _repositorio.Entradas(negocio, 2)).Select(e => e.Id));
        Assert.Equal(segunda.Lineas, (await _repositorio.Entrada(negocio, segunda.Id))!.Lineas);
        Assert.Null(await _repositorio.Entrada(await CrearNegocio(), segunda.Id));
    }

    private Entrada Nueva(Guid negocio, DateOnly fecha, params LineaDeEntrada[] lineas) =>
        new(negocio, Guid.NewGuid(), fecha, "", "", _dueno, lineas);

    private async Task<(Guid, bool, decimal?, DateOnly?)[]> Precios(Guid negocio, Guid primero) =>
        [.. (await _repositorio.ProveedoresDeProductos(negocio)).OrderBy(p => p.ProveedorId != primero)
            .Select(p => (p.ProveedorId, p.Habitual, p.UltimoPrecio, p.UltimoPrecioFecha))];

    private async Task<Guid> CrearNegocio()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        await _repositorio.CrearNegocio(negocio, [new(negocio.Id, _dueno, "Ana", Rol.Dueno)]);
        return negocio.Id;
    }

    private Task CrearProducto(Guid negocio, Guid id) => _repositorio.CrearProducto(new(negocio, id, "Arroz", 58m));

    private async Task<Guid> CrearProveedor(Guid negocio, string nombre)
    {
        var proveedor = new Proveedor(negocio, Guid.NewGuid(), nombre, "", "");
        await _repositorio.GuardarProveedor(proveedor);
        return proveedor.Id;
    }
}

public class EntradasEnMemoria(EnMemoria almacen) : EntradasPruebas(almacen), IClassFixture<EnMemoria>;

public class EntradasEnPostgres(EnPostgres almacen) : EntradasPruebas(almacen), IClassFixture<EnPostgres>;
