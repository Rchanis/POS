using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class ListaDeComprasPruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2026, 12, 30, 15, 30, 0, DateTimeKind.Utc);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Sin_cambios_no_hay_nada_guardado()
    {
        var n = await Nuevo();

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(0, await _repositorio.CosasCompradas(n.Id));
    }

    [Fact]
    public async Task Marcar_lo_de_la_tienda_guarda_lo_que_se_compro()
    {
        var n = await Nuevo();

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Comprar(n.Arroz, 6m, n.Socio, 66.95m)));

        var linea = Assert.Single(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(n.Arroz, linea.Cosa);
        Assert.Equal(new Marca(EstadoEnLista.Comprado, 6m, n.Socio, 66.95m), linea.Marca);
        Assert.Equal(Hoy, linea.MarcaEn);
        Assert.Equal(1, await _repositorio.CosasCompradas(n.Id));
        Assert.Empty(await _repositorio.LineasDelViaje((await Nuevo()).Id));
    }

    [Fact]
    public async Task Marcar_una_linea_de_Encargo_la_pone_en_camino_y_quitarla_la_regresa()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);

        await Cambiar(n, Comprar(silla, null, null, null));
        Assert.Equal(EstadoDeLinea.Comprado, await Estado(n, silla));
        Assert.Equal(1, await _repositorio.CosasCompradas(n.Id));

        await Cambiar(n, Poner(silla, EstadoEnLista.NoHabia, 1));
        Assert.Equal(EstadoDeLinea.Pendiente, await Estado(n, silla));
        await Cambiar(n, Comprar(silla, null, null, 300m, 2));
        await Cambiar(n, Poner(silla, EstadoEnLista.PorComprar, 3));

        Assert.Equal(EstadoDeLinea.Pendiente, await Estado(n, silla));
        Assert.Equal(0, await _repositorio.CosasCompradas(n.Id));
        Assert.Equal(EstadoEnLista.PorComprar, Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Estado);
    }

    [Fact]
    public async Task Cada_parte_guarda_lo_suyo_y_no_toca_las_demas()
    {
        var n = await Nuevo();

        await Cambiar(n, Comprar(n.Arroz, 6m, n.Socio, null, 5));
        await Cambiar(n, new(n.Arroz, Hoy.AddMinutes(1)) { ProveedorId = n.Empresas });
        await Cambiar(n, new(n.Arroz, Hoy.AddMinutes(2)) { DeLaTienda = new(8.5m, true) });

        var linea = Assert.Single(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(new Marca(EstadoEnLista.Comprado, 6m, n.Socio, null), linea.Marca);
        Assert.Equal((n.Empresas, Hoy.AddMinutes(1)), (linea.ProveedorId, linea.ProveedorEn));
        Assert.Equal((new DeLaTienda(8.5m, true), Hoy.AddMinutes(2)), (linea.DeLaTienda, linea.DeLaTiendaEn));
    }

    [Fact]
    public async Task Lo_que_sube_tarde_no_deshace_un_cambio_mas_nuevo()
    {
        var n = await Nuevo();
        await Cambiar(n, Comprar(n.Arroz, 6m, n.Socio, 60m, 10));
        await Cambiar(n, new(n.Arroz, Hoy.AddMinutes(10)) { ProveedorId = n.Socio, DeLaTienda = new(9m, true) });

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Poner(n.Arroz, EstadoEnLista.NoHabia, 5)));
        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Comprar(n.Arroz, 1m, null, null, 5)));
        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Comprar(n.Arroz, 1m, null, 60m, 5)));
        await Cambiar(n, new(n.Arroz, Hoy.AddMinutes(5)) { ProveedorId = n.Empresas, DeLaTienda = new(null, false) });

        var linea = Assert.Single(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(new Marca(EstadoEnLista.Comprado, 6m, n.Socio, 60m), linea.Marca);
        Assert.Equal((n.Socio, new DeLaTienda(9m, true)), (linea.ProveedorId, linea.DeLaTienda));
    }

    [Fact]
    public async Task Una_compra_que_llega_tarde_y_queda_sin_efecto_se_dice()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Cambiar(n, Poner(silla, EstadoEnLista.NoHabia, 10));

        Assert.Equal(ResultadoDeCambio.HayUnoMasNuevo, await Cambiar(n, Comprar(silla, null, null, 300m, 5)));

        Assert.Equal(EstadoDeLinea.Pendiente, await Estado(n, silla));
        Assert.Equal(EstadoEnLista.NoHabia, Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Estado);
    }

    [Theory]
    [InlineData(310)]
    [InlineData(null)]
    public async Task Un_precio_que_llega_tarde_y_no_queda_se_dice(int? elMasNuevo)
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Cambiar(n, Comprar(silla, null, null, elMasNuevo, 10));

        Assert.Equal(ResultadoDeCambio.HayOtroPrecio, await Cambiar(n, Comprar(silla, null, null, 300m, 5)));

        Assert.Equal(elMasNuevo, Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Precio);
    }

    [Fact]
    public async Task Repetir_la_misma_operacion_no_hace_nada_aunque_despues_haya_cambiado()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        // Del mismo instante: solo el id dice que la segunda es una repetición.
        var (operacion, comprar) = (Guid.NewGuid(), Comprar(silla, null, null, null));
        await Cambiar(n, comprar, operacion);
        await Cambiar(n, Poner(silla, EstadoEnLista.PorComprar, 0));

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, comprar, operacion));

        Assert.Equal(EstadoDeLinea.Pendiente, await Estado(n, silla));
    }

    [Fact]
    public async Task Un_reloj_adelantado_no_gana_para_siempre()
    {
        var n = await Nuevo();

        await Cambiar(n, Comprar(n.Arroz, 6m, null, null) with { En = DateTime.UtcNow.AddYears(1) });
        await Cambiar(n, Poner(n.Arroz, EstadoEnLista.PorComprar, 0) with { En = DateTime.UtcNow.AddMinutes(1) });

        Assert.Equal(EstadoEnLista.PorComprar, Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Estado);
    }

    [Fact]
    public async Task Al_llegar_lo_comprado_ya_no_falta_por_llegar_y_no_se_quita_de_comprado()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Cambiar(n, Comprar(silla, null, n.Socio, 300m));

        Assert.True(await _repositorio.MarcarLlego(n.Id, silla.EncargoId!.Value, silla.LineaId!.Value));

        Assert.Equal(0, await _repositorio.CosasCompradas(n.Id));
        Assert.Equal(ResultadoDeCambio.YaLlego, await Cambiar(n, Poner(silla, EstadoEnLista.PorComprar, 1)));
        Assert.Equal(EstadoDeLinea.Tienda, await Estado(n, silla));
    }

    [Theory]
    [InlineData(EstadoDeLinea.Tienda, 0)]
    [InlineData(EstadoDeLinea.Entregado, 0)]
    [InlineData(EstadoDeLinea.Cancelado, 1)]
    public async Task Lo_comprado_para_una_linea_que_ya_cambio_se_guarda_sin_tocarla(EstadoDeLinea estado, int porLlegar)
    {
        var n = await Nuevo();
        var silla = await Encargar(n, estado);

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Comprar(silla, null, n.Socio, 300m)));

        Assert.Equal(estado, await Estado(n, silla));
        Assert.Equal(300m, Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Precio);
        Assert.Equal(porLlegar, await _repositorio.CosasCompradas(n.Id));
    }

    [Theory]
    [InlineData(EstadoDeLinea.Tienda, ResultadoDeCambio.YaLlego)]
    [InlineData(EstadoDeLinea.Entregado, ResultadoDeCambio.YaLlego)]
    [InlineData(EstadoDeLinea.Cancelado, ResultadoDeCambio.Hecho)]
    public async Task Lo_que_ya_llego_no_se_quita_de_comprado(EstadoDeLinea estado, ResultadoDeCambio esperado)
    {
        var n = await Nuevo();
        var silla = await Encargar(n, estado);
        await Cambiar(n, Comprar(silla, null, null, 300m));

        Assert.Equal(esperado, await Cambiar(n, Poner(silla, EstadoEnLista.PorComprar, 1)));

        Assert.Equal(estado, await Estado(n, silla));
        Assert.Equal(esperado == ResultadoDeCambio.YaLlego ? EstadoEnLista.Comprado : EstadoEnLista.PorComprar,
            Assert.Single(await _repositorio.LineasDelViaje(n.Id)).Marca!.Estado);
    }

    [Fact]
    public async Task No_guarda_lo_que_no_es_del_Negocio()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var silla = await Encargar(otro);

        Assert.Equal(ResultadoDeCambio.NoExiste, await Cambiar(n, Comprar(silla, null, null, null)));
        Assert.Equal(ResultadoDeCambio.NoExiste, await Cambiar(n, Comprar(otro.Arroz, 1m, null, null)));

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(EstadoDeLinea.Pendiente, await Estado(otro, silla));
    }

    [Fact]
    public async Task Los_primeros_cambios_a_la_vez_abren_un_solo_Viaje_y_cuentan_todos()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        var (repetida, comprar) = (Guid.NewGuid(), Comprar(silla, null, null, null));

        await Task.WhenAll(Enumerable.Range(0, 20).Select(i => Task.Run(() => i % 2 == 0
            ? Cambiar(n, comprar, repetida)
            : Cambiar(n, new(n.Arroz, Hoy.AddMinutes(i)) { DeLaTienda = new(i, true) }))));

        var lineas = await _repositorio.LineasDelViaje(n.Id);
        Assert.Equal(2, lineas.Count);
        Assert.Equal(19m, lineas.Single(l => l.Cosa == n.Arroz).DeLaTienda!.Cantidad);
        Assert.Equal(EstadoDeLinea.Comprado, await Estado(n, silla));
    }

    [Fact]
    public async Task Marcar_no_cambia_Existencias_ni_precios()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);

        await Cambiar(n, Comprar(n.Arroz, 6m, n.Socio, 66.95m));
        await Cambiar(n, Comprar(silla, null, n.Socio, 999m));

        Assert.Empty(await _repositorio.Existencias(n.Id));
        Assert.Empty(await _repositorio.ProveedoresDeProductos(n.Id));
        var linea = Assert.Single(await _repositorio.Encargos(n.Id)).Lineas[0];
        Assert.Equal((100m, 80m), (linea.Precio, linea.CostoEstimado));
        Assert.Empty(linea.Cambios);
    }

    [Fact]
    public async Task Con_cosas_compradas_no_se_apaga_Compras()
    {
        var n = await Nuevo();
        await _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, true);
        await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, true);
        await Cambiar(n, Comprar(n.Arroz, 6m, null, null));

        Assert.False(await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, false));
        Assert.True(await _repositorio.GuardarFuncion(n.Id, Funcion.Encargos, false));
        Assert.Equal([Funcion.Compras], await _repositorio.Funciones(n.Id));

        await Cambiar(n, Poner(n.Arroz, EstadoEnLista.NoHabia, 1));
        Assert.True(await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, false));
    }

    [Fact]
    public async Task Apagada_solo_guarda_lo_que_no_pide_revisarla_o_ya_estaba_guardado()
    {
        var n = await Nuevo();
        var (operacion, comprar) = (Guid.NewGuid(), Comprar(n.Arroz, 6m, null, null));

        Assert.Equal(ResultadoDeCambio.FuncionApagada,
            await _repositorio.CambiarLista(n.Id, operacion, comprar, soloSiEstaEncendida: true));
        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, comprar, operacion));
        Assert.Equal(ResultadoDeCambio.Hecho,
            await _repositorio.CambiarLista(n.Id, operacion, comprar, soloSiEstaEncendida: true));
    }

    [Fact]
    public async Task Apagar_y_marcar_a_la_vez_nunca_deja_algo_comprado_con_Compras_apagada()
    {
        for (var vuelta = 0; vuelta < 40; vuelta++)
        {
            var n = await Nuevo();
            await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, true);

            var marcar = Task.Run(() =>
                _repositorio.CambiarLista(n.Id, Guid.NewGuid(), Comprar(n.Arroz, 6m, null, null), true));
            var apagar = Task.Run(() => _repositorio.GuardarFuncion(n.Id, Funcion.Compras, false));

            Assert.NotEqual(await marcar == ResultadoDeCambio.Hecho, await apagar);
            Assert.Equal(await apagar ? 0 : 1, await _repositorio.CosasCompradas(n.Id));
        }
    }

    [Fact]
    public async Task El_Minimo_es_opcional_y_se_puede_quitar()
    {
        var n = await Nuevo();
        Assert.Empty(await _repositorio.Minimos(n.Id));

        Assert.True(await _repositorio.GuardarMinimo(n.Id, n.Arroz.ProductoId!.Value, 4.5m));
        Assert.Equal(new() { [n.Arroz.ProductoId.Value] = 4.5m }, new Dictionary<Guid, decimal>(await _repositorio.Minimos(n.Id)));
        Assert.Empty(await _repositorio.Minimos((await Nuevo()).Id));

        Assert.True(await _repositorio.GuardarMinimo(n.Id, n.Arroz.ProductoId.Value, null));
        Assert.Empty(await _repositorio.Minimos(n.Id));
        Assert.False(await _repositorio.GuardarMinimo(n.Id, Guid.NewGuid(), 1m));
    }

    private static CambioDeLista Comprar(Cosa cosa, decimal? cantidad, Guid? proveedor, decimal? precio, int minutos = 0) =>
        new(cosa, Hoy.AddMinutes(minutos)) { Marca = new(EstadoEnLista.Comprado, cantidad, proveedor, precio) };

    private static CambioDeLista Poner(Cosa cosa, EstadoEnLista estado, int minutos) =>
        new(cosa, Hoy.AddMinutes(minutos)) { Marca = new(estado) };

    private Task<ResultadoDeCambio> Cambiar(DatosDeNegocio n, CambioDeLista cambio, Guid? operacion = null) =>
        _repositorio.CambiarLista(n.Id, operacion ?? Guid.NewGuid(), cambio, soloSiEstaEncendida: false);

    private async Task<EstadoDeLinea> Estado(DatosDeNegocio n, Cosa cosa) =>
        (await _repositorio.Encargos(n.Id)).Single(e => e.Id == cosa.EncargoId).Lineas.Single(l => l.Id == cosa.LineaId).Estado;

    private async Task<Cosa> Encargar(DatosDeNegocio n, EstadoDeLinea estado = EstadoDeLinea.Pendiente)
    {
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, Hoy,
            [new(Guid.NewGuid(), null, "Silla", 1m, 100m, 80m, null, null, estado)]);
        await _repositorio.CrearEncargo(encargo, false);
        return Cosa.DeEncargo(encargo.Id, encargo.Lineas[0].Id);
    }

    private record DatosDeNegocio(Guid Id, Guid Dueno, Guid Cliente, Cosa Arroz, Guid Empresas, Guid Socio);

    private async Task<DatosDeNegocio> Nuevo()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(negocio, [dueno]);
        var cliente = new Cliente(negocio.Id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        var arroz = new Producto(negocio.Id, Guid.NewGuid(), "Arroz", 58m);
        await _repositorio.CrearProducto(arroz);
        var (empresas, socio) = (Guid.NewGuid(), Guid.NewGuid());
        await _repositorio.GuardarProveedor(new(negocio.Id, empresas, "PriceSmart empresas", "", ""));
        await _repositorio.GuardarProveedor(new(negocio.Id, socio, "PriceSmart socio", "", ""));
        return new(negocio.Id, dueno.Id, cliente.Id, Cosa.DeLaTienda(arroz.Id), empresas, socio);
    }
}

public class ListaDeComprasEnMemoria(EnMemoria almacen) : ListaDeComprasPruebas(almacen), IClassFixture<EnMemoria>;

public class ListaDeComprasEnPostgres(EnPostgres almacen) : ListaDeComprasPruebas(almacen), IClassFixture<EnPostgres>;
