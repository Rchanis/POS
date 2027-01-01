using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class EncargosPruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2027, 1, 9, 15, 30, 0, DateTimeKind.Utc);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_un_Encargo_con_sus_lineas_en_orden()
    {
        var n = await Nuevo();
        var arroz = new Producto(n.Id, Guid.NewGuid(), "Arroz", 58m);
        await _repositorio.CrearProducto(arroz);
        var foto = new Foto(n.Id, Guid.NewGuid(), "image/png", [1, 2, 3]);
        await _repositorio.GuardarFoto(foto);
        var encargo = n.Encargo(
            new(Guid.NewGuid(), null, "Silla", 2.5m, 342m, 285.10m, "https://ejemplo.com/silla", foto.Id, EstadoDeLinea.Pendiente),
            new(Guid.NewGuid(), arroz.Id, "Arroz", 1m, 58m, null, null, null, EstadoDeLinea.Comprado));

        Assert.True(await _repositorio.CrearEncargo(encargo, soloSiEstaEncendida: false));

        var leido = Assert.Single(await _repositorio.Encargos(n.Id));
        Assert.Equal(encargo with { Lineas = [], Anticipos = [], Ventas = [], Devueltos = [] },
            leido with { Lineas = [], Anticipos = [], Ventas = [], Devueltos = [] });
        Assert.Equal(encargo.Lineas, leido.Lineas.Select(l => l with { Cambios = encargo.Lineas[0].Cambios }));
        Assert.All(leido.Lineas, l => Assert.Empty(l.Cambios));
        Assert.Empty(await _repositorio.Encargos((await Nuevo()).Id));
    }

    [Fact]
    public async Task Crear_dos_veces_el_mismo_Encargo_deja_el_primero()
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla"));

        await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => _repositorio.CrearEncargo(encargo, false)));
        Assert.True(await _repositorio.CrearEncargo(encargo with { Nota = "otra" }, false));

        var leido = Assert.Single(await _repositorio.Encargos(n.Id));
        Assert.Equal(encargo.Nota, leido.Nota);
        Assert.Single(leido.Lineas);
    }

    [Fact]
    public async Task Los_mas_nuevos_van_primero()
    {
        var n = await Nuevo();
        var viejo = n.Encargo(Linea("Silla"));
        var nuevo = n.Encargo(Linea("Mesa")) with { AnotadoEn = Hoy.AddDays(1) };
        await _repositorio.CrearEncargo(viejo, false);
        await _repositorio.CrearEncargo(nuevo, false);

        Assert.Equal([nuevo.Id, viejo.Id], (await _repositorio.Encargos(n.Id)).Select(e => e.Id));
    }

    [Fact]
    public async Task Solo_cuenta_como_abierto_el_que_tiene_una_linea_abierta()
    {
        var n = await Nuevo();
        foreach (var estados in new EstadoDeLinea[][]
                 {
                     [EstadoDeLinea.Pendiente, EstadoDeLinea.Pendiente], [EstadoDeLinea.Entregado, EstadoDeLinea.Tienda],
                     [EstadoDeLinea.Comprado], [EstadoDeLinea.Entregado, EstadoDeLinea.Cancelado],
                 })
            await _repositorio.CrearEncargo(n.Encargo([.. estados.Select(e => Linea("x") with { Estado = e })]), false);

        Assert.Equal(3, await _repositorio.EncargosAbiertos(n.Id));
    }

    [Fact]
    public async Task Cambiar_el_precio_deja_quien_cuando_antes_y_despues()
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla"), Linea("Mesa"));
        await _repositorio.CrearEncargo(encargo, false);
        var silla = encargo.Lineas[0].Id;

        Assert.Equal(ResultadoDePrecio.Hecho, await _repositorio.CambiarPrecio(n.Id, encargo.Id, silla, 120.50m, null, n.Dueno, Hoy.AddHours(1)));
        Assert.Equal(ResultadoDePrecio.Hecho, await _repositorio.CambiarPrecio(n.Id, encargo.Id, silla, 120.50m, 100m, n.Dueno, Hoy.AddHours(2)));
        Assert.Equal(ResultadoDePrecio.Hecho, await _repositorio.CambiarPrecio(n.Id, encargo.Id, silla, 90m, 120.5m, n.Dueno, Hoy.AddHours(3)));

        var lineas = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas;
        Assert.Equal(90m, lineas[0].Precio);
        Assert.Equal(
            [new("Ana", Hoy.AddHours(1), 100m, 120.50m), new("Ana", Hoy.AddHours(3), 120.50m, 90m)], lineas[0].Cambios);
        Assert.Equal(100m, lineas[1].Precio);
        Assert.Empty(lineas[1].Cambios);
    }

    [Theory]
    [InlineData(EstadoDeLinea.Comprado, true)]
    [InlineData(EstadoDeLinea.Tienda, true)]
    [InlineData(EstadoDeLinea.Entregado, false)]
    [InlineData(EstadoDeLinea.Cancelado, false)]
    public async Task El_precio_se_cambia_solo_mientras_la_linea_esta_abierta(EstadoDeLinea estado, bool sePuede)
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla") with { Estado = estado });
        await _repositorio.CrearEncargo(encargo, false);

        Assert.Equal(
            sePuede ? ResultadoDePrecio.Hecho : ResultadoDePrecio.LineaCerrada,
            await _repositorio.CambiarPrecio(n.Id, encargo.Id, encargo.Lineas[0].Id, 5m, 100m, n.Dueno, Hoy));

        var linea = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0];
        Assert.Equal(sePuede ? 5m : 100m, linea.Precio);
        Assert.Equal(sePuede ? 1 : 0, linea.Cambios.Count);
    }

    [Fact]
    public async Task No_cambia_el_precio_desde_otro_Negocio_ni_de_una_linea_que_no_existe()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var encargo = n.Encargo(Linea("Silla"));
        await _repositorio.CrearEncargo(encargo, false);

        foreach (var (negocio, encargoId, lineaId) in new[]
                 {
                     (otro, encargo.Id, encargo.Lineas[0].Id), (n, encargo.Id, Guid.NewGuid()), (n, Guid.NewGuid(), encargo.Lineas[0].Id),
                 })
            Assert.Equal(ResultadoDePrecio.LineaCerrada,
                await _repositorio.CambiarPrecio(negocio.Id, encargoId, lineaId, 5m, null, negocio.Dueno, Hoy));
    }

    [Fact]
    public async Task De_dos_cambios_sobre_el_mismo_precio_solo_queda_uno()
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla"));
        await _repositorio.CrearEncargo(encargo, false);

        var resultados = await Task.WhenAll(Enumerable.Range(1, 10).Select(i => Task.Run(() =>
            _repositorio.CambiarPrecio(n.Id, encargo.Id, encargo.Lineas[0].Id, i, 100m, n.Dueno, Hoy))));

        Assert.Single(resultados, ResultadoDePrecio.Hecho);
        Assert.Equal(9, resultados.Count(r => r == ResultadoDePrecio.YaCambio));
        Assert.Single(Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0].Cambios);
    }

    [Fact]
    public async Task Cambios_de_precio_a_la_vez_quedan_encadenados_en_el_historial()
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla"));
        await _repositorio.CrearEncargo(encargo, false);

        await Task.WhenAll(Enumerable.Range(1, 20).Select(i => Task.Run(() =>
            _repositorio.CambiarPrecio(n.Id, encargo.Id, encargo.Lineas[0].Id, i, null, n.Dueno, Hoy))));

        var linea = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0];
        Assert.Equal(20, linea.Cambios.Count);
        var precio = 100m;
        foreach (var cambio in linea.Cambios)
        {
            Assert.Equal(precio, cambio.Antes);
            precio = cambio.Despues;
        }
        Assert.Equal(precio, linea.Precio);
    }

    [Theory]
    [InlineData(EstadoDeLinea.Pendiente, EstadoDeLinea.Tienda)]
    [InlineData(EstadoDeLinea.Comprado, EstadoDeLinea.Tienda)]
    [InlineData(EstadoDeLinea.Tienda, EstadoDeLinea.Tienda)]
    [InlineData(EstadoDeLinea.Entregado, EstadoDeLinea.Entregado)]
    [InlineData(EstadoDeLinea.Cancelado, EstadoDeLinea.Cancelado)]
    public async Task Llego_aparta_solo_esa_linea_si_sigue_abierta(EstadoDeLinea antes, EstadoDeLinea despues)
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla") with { Estado = antes }, Linea("Mesa"));
        await _repositorio.CrearEncargo(encargo, false);

        Assert.Equal(despues == EstadoDeLinea.Tienda, await _repositorio.MarcarLlego(n.Id, encargo.Id, encargo.Lineas[0].Id));

        Assert.Equal([despues, EstadoDeLinea.Pendiente],
            Assert.Single(await _repositorio.Encargos(n.Id)).Lineas.Select(l => l.Estado));
    }

    [Fact]
    public async Task Llego_no_toca_lo_de_otro_Negocio_ni_una_linea_que_no_existe()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var encargo = n.Encargo(Linea("Silla"));
        await _repositorio.CrearEncargo(encargo, false);

        Assert.False(await _repositorio.MarcarLlego(otro.Id, encargo.Id, encargo.Lineas[0].Id));
        Assert.False(await _repositorio.MarcarLlego(n.Id, encargo.Id, Guid.NewGuid()));
        Assert.False(await _repositorio.MarcarLlego(n.Id, Guid.NewGuid(), encargo.Lineas[0].Id));

        Assert.Equal(EstadoDeLinea.Pendiente, Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0].Estado);
    }

    [Fact]
    public async Task Llego_y_cambios_de_precio_a_la_vez_no_se_pisan()
    {
        var n = await Nuevo();
        var encargo = n.Encargo(Linea("Silla"), Linea("Mesa"));
        await _repositorio.CrearEncargo(encargo, false);

        var marcas = Enumerable.Range(0, 20).Select(i => Task.Run(() =>
            _repositorio.MarcarLlego(n.Id, encargo.Id, encargo.Lineas[i % 2].Id))).ToList();
        var precios = Enumerable.Range(1, 10).Select(i => Task.Run(() =>
            _repositorio.CambiarPrecio(n.Id, encargo.Id, encargo.Lineas[0].Id, i, null, n.Dueno, Hoy))).ToList();

        Assert.All(await Task.WhenAll(marcas), Assert.True);
        Assert.All(await Task.WhenAll(precios), r => Assert.Equal(ResultadoDePrecio.Hecho, r));
        var lineas = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas;
        Assert.All(lineas, l => Assert.Equal(EstadoDeLinea.Tienda, l.Estado));
        Assert.Equal(10, lineas[0].Cambios.Count);
    }

    [Fact]
    public async Task Con_Encargos_abiertos_no_se_apaga_la_Funcion()
    {
        var n = await Nuevo();
        await _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, true);
        await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, true);
        await _repositorio.CrearEncargo(n.Encargo(Linea("Silla")), true);

        Assert.False(await _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, false));
        Assert.True(await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, false));

        Assert.Equal([Funcion.Encargos], await _repositorio.Funciones(n.Id));
    }

    [Fact]
    public async Task Apagada_solo_guarda_lo_que_no_pide_revisarla()
    {
        var n = await Nuevo();

        Assert.False(await _repositorio.CrearEncargo(n.Encargo(Linea("Silla")), soloSiEstaEncendida: true));
        Assert.Empty(await _repositorio.Encargos(n.Id));
        Assert.True(await _repositorio.CrearEncargo(n.Encargo(Linea("Silla")), soloSiEstaEncendida: false));
    }

    [Fact]
    public async Task Apagar_y_anotar_a_la_vez_nunca_deja_un_Encargo_abierto_con_la_Funcion_apagada()
    {
        for (var vuelta = 0; vuelta < 40; vuelta++)
        {
            var n = await Nuevo();
            await _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, true);

            var anotar = Task.Run(() => _repositorio.CrearEncargo(n.Encargo(Linea("Silla")), true));
            var apagar = Task.Run(() => _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, false));

            Assert.NotEqual(await anotar, await apagar);
            Assert.Equal(await anotar ? 1 : 0, (await _repositorio.Encargos(n.Id)).Count);
            Assert.Equal(await apagar ? [] : [Funcion.Encargos], await _repositorio.Funciones(n.Id));
        }
    }

    [Fact]
    public async Task Un_telefono_repetido_devuelve_al_Cliente_que_ya_lo_tiene()
    {
        var n = await Nuevo();
        var marta = new Cliente(n.Id, Guid.NewGuid(), "Marta", "5555-0101");
        var otra = new Cliente(n.Id, Guid.NewGuid(), "Otra", "+502 5555 0101");

        Assert.Equal(marta, await _repositorio.CrearCliente(marta, false));
        Assert.Equal(marta, await _repositorio.CrearCliente(marta, false));
        Assert.Equal(marta, await _repositorio.CrearCliente(otra, false));
        Assert.Equal([marta, n.Cliente], await _repositorio.Clientes(n.Id));

        Assert.Equal(otra, await _repositorio.CrearCliente(otra, aunqueSeRepita: true));
        Assert.Equal([marta, otra, n.Cliente], await _repositorio.Clientes(n.Id));
    }

    [Fact]
    public async Task Registrar_a_la_vez_el_mismo_telefono_deja_un_solo_Cliente()
    {
        var n = await Nuevo();

        await Task.WhenAll(Enumerable.Range(0, 10).Select(i => Task.Run(() =>
            _repositorio.CrearCliente(new(n.Id, Guid.NewGuid(), $"Marta {i}", "5555-0101"), false))));

        Assert.Equal(2, (await _repositorio.Clientes(n.Id)).Count);
    }

    [Fact]
    public async Task Una_Foto_no_se_lee_desde_otro_Negocio_ni_se_reemplaza()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var foto = new Foto(n.Id, Guid.NewGuid(), "image/png", [1, 2, 3]);

        await _repositorio.GuardarFoto(foto);
        await _repositorio.GuardarFoto(foto with { Datos = [9] });

        Assert.Equal([1, 2, 3], (await _repositorio.Foto(n.Id, foto.Id))!.Datos);
        Assert.Null(await _repositorio.Foto(otro.Id, foto.Id));
    }

    [Fact]
    public async Task El_porcentaje_empieza_en_20_y_es_de_cada_Negocio()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());

        await _repositorio.GuardarPorcentajeSugerido(n.Id, 32.5m);

        Assert.Equal(32.5m, await _repositorio.PorcentajeSugerido(n.Id));
        Assert.Equal(20m, await _repositorio.PorcentajeSugerido(otro.Id));
    }

    private static LineaDeEncargo Linea(string descripcion) =>
        new(Guid.NewGuid(), null, descripcion, 1m, 100m, null, null, null, EstadoDeLinea.Pendiente);

    private record DatosDeNegocio(Guid Id, Guid Dueno, Cliente Cliente)
    {
        public Encargo Encargo(params LineaDeEncargo[] lineas) =>
            new(Id, Guid.NewGuid(), Cliente.Id, "Color claro", Dueno, Hoy, lineas);
    }

    private async Task<DatosDeNegocio> Nuevo()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(negocio, [dueno]);
        var cliente = new Cliente(negocio.Id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        return new(negocio.Id, dueno.Id, cliente);
    }
}

public class EncargosEnMemoria(EnMemoria almacen) : EncargosPruebas(almacen), IClassFixture<EnMemoria>;

public class EncargosEnPostgres(EnPostgres almacen) : EncargosPruebas(almacen), IClassFixture<EnPostgres>;
