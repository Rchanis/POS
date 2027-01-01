using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

/// <summary>El precio que alguien vio con un Proveedor, y hasta cuándo se usa para comparar.</summary>
public abstract class PreciosConfirmadosPruebas(IAlmacen almacen)
{
    /// <summary>En Guatemala, el 30 a las 10:00.</summary>
    private static readonly DateTime El30 = new(2026, 12, 30, 16, 0, 0, DateTimeKind.Utc);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_cada_confirmacion_con_su_fecha_y_quien_la_hizo_sin_tocar_otros_precios()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        await Entrar(n, 40m, new(2026, 12, 20));
        var (precios, hay) = (await _repositorio.ProveedoresDeProductos(n.Id), await _repositorio.Existencias(n.Id));
        var silla = await Encargar(n);

        PrecioConfirmado[] confirmados =
        [
            new(n.Arroz, n.Socio, 42.10m, El30, n.Dueno), new(silla, n.Socio, 300m, El30.AddMinutes(1), n.Dueno),
            new(n.Arroz, n.Socio, 43m, El30.AddMinutes(2), n.Dueno),
        ];
        foreach (var c in confirmados) Assert.True(await _repositorio.ConfirmarPrecio(n.Id, c));

        Assert.Equal(confirmados, await _repositorio.PreciosConfirmados(n.Id));
        Assert.Equal(precios, await _repositorio.ProveedoresDeProductos(n.Id));
        Assert.Equal(hay, await _repositorio.Existencias(n.Id));
        Assert.Empty(await _repositorio.PreciosConfirmados(otro.Id));
    }

    [Fact]
    public async Task Solo_de_algo_que_existe_y_el_de_un_Producto_va_en_el_Producto()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var (silla, arroz) = (await Encargar(n), await Encargar(n, n.Arroz.ProductoId));

        Assert.False(await Confirmar(n, arroz, 1m, El30));
        Assert.False(await Confirmar(n, Cosa.DeEncargo(silla.EncargoId!.Value, Guid.NewGuid()), 1m, El30));
        Assert.False(await Confirmar(otro, silla, 1m, El30));
        Assert.Empty(await _repositorio.PreciosConfirmados(n.Id));
    }

    [Theory]
    [InlineData(29, false)] // mercadería de antes de confirmar
    [InlineData(30, true)]
    [InlineData(31, true)]
    public async Task Una_Entrada_de_ese_dia_o_despues_hace_que_deje_de_usarse(int dia, bool deja)
    {
        var n = await Nuevo();
        // Las 23:00 del 30 en Guatemala ya es 31 en UTC.
        await Confirmar(n, n.Arroz, 42m, El30.AddHours(13));
        await _repositorio.ConfirmarPrecio(n.Id, new(n.Arroz, n.Empresas, 41m, El30, n.Dueno));
        await _repositorio.ConfirmarPrecio(n.Id, new(n.Cafe, n.Socio, 90m, El30, n.Dueno));

        await Entrar(n, 44m, new(2026, 12, dia));

        var confirmados = await _repositorio.PreciosConfirmados(n.Id);
        Assert.Equal(deja, confirmados[0].Hasta is not null);
        // Ni otro Proveedor ni otro Producto.
        Assert.All(confirmados.Skip(1), c => Assert.Null(c.Hasta));
    }

    [Fact]
    public async Task Lo_confirmado_despues_de_la_Entrada_se_usa_y_repetir_la_Entrada_no_lo_quita()
    {
        var n = await Nuevo();
        var entrada = new Entrada(n.Id, Guid.NewGuid(), new(2026, 12, 30), "", "", n.Dueno,
            [new(n.Arroz.ProductoId!.Value, 1m, 44m, n.Socio)]);
        await _repositorio.RegistrarEntrada(entrada);
        await Confirmar(n, n.Arroz, 45m, El30.AddHours(1));
        await _repositorio.RegistrarEntrada(entrada);

        Assert.Null(Assert.Single(await _repositorio.PreciosConfirmados(n.Id)).Hasta);
    }

    [Fact]
    public async Task Al_llegar_el_Viaje_deja_de_usarse_desde_que_se_compro()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Confirmar(n, n.Arroz, 42m, El30);
        await Confirmar(n, silla, 300m, El30);
        await Comprar(n, n.Arroz, 44m, El30.AddHours(1));
        await Comprar(n, silla, 310m, El30.AddHours(1));
        // Después de comprar: son para la próxima vez.
        await Confirmar(n, n.Arroz, 45m, El30.AddHours(2));
        await Confirmar(n, silla, 320m, El30.AddHours(2));
        Assert.All(await _repositorio.PreciosConfirmados(n.Id), c => Assert.Null(c.Hasta)); // todavía se puede deshacer

        var viaje = await Llego(n);

        var confirmados = await _repositorio.PreciosConfirmados(n.Id);
        Assert.Equal([(42m, El30.AddHours(1)), (300m, El30.AddHours(1)), (45m, null), (320m, null)],
            confirmados.Select(c => (c.Precio, c.Hasta)));
        // El Viaje recuerda que se comparó con lo confirmado antes de comprar, y no con lo de después.
        Assert.Equal([(42m, Referencia.Confirmado), (300m, Referencia.Confirmado)],
            (await _repositorio.Recibido(n.Id, viaje)).OrderBy(r => r.Costo).Select(r => (r.PrecioAnterior!.Value, r.Referencia!.Value)));
        Assert.Equal(44m, (await _repositorio.ProveedoresDeProductos(n.Id)).Single().UltimoPrecio);
    }

    [Fact]
    public async Task Lo_comprado_de_un_Producto_para_un_Encargo_tambien_cuenta_y_sin_precio_cuenta_al_completarlo()
    {
        var n = await Nuevo();
        var arroz = await Encargar(n, n.Arroz.ProductoId);
        await Confirmar(n, n.Arroz, 42m, El30);
        await Comprar(n, arroz, null, El30.AddHours(1));
        await Llego(n);
        Assert.Null(Assert.Single(await _repositorio.PreciosConfirmados(n.Id)).Hasta);

        await _repositorio.CompletarCostoDeEncargo(n.Id, arroz.EncargoId!.Value, arroz.LineaId!.Value, 44m);

        Assert.Equal(El30.AddHours(1), Assert.Single(await _repositorio.PreciosConfirmados(n.Id)).Hasta);
    }

    [Fact]
    public async Task Con_los_Codigos_apagados_el_Viaje_no_se_compara_con_lo_confirmado()
    {
        var n = await Nuevo();
        await _repositorio.GuardarFuncion(n.Id, Funcion.CodigosDelProveedor, false);
        await Entrar(n, 40m, new(2026, 12, 20));
        await Confirmar(n, n.Arroz, 42m, El30);
        await Comprar(n, n.Arroz, 44m, El30.AddHours(1));

        var recibido = Assert.Single(await _repositorio.Recibido(n.Id, await Llego(n)));

        Assert.Equal((40m, Referencia.UltimoPrecio), (recibido.PrecioAnterior, recibido.Referencia));
    }

    [Fact]
    public async Task Una_compra_recuerda_desde_cuando_aunque_se_corrija_su_precio()
    {
        var n = await Nuevo();
        async Task<DateTime?> CompradoEn() => Assert.Single(await _repositorio.LineasDelViaje(n.Id)).CompradoEn;

        await Comprar(n, n.Arroz, null, El30);
        await Comprar(n, n.Arroz, 44m, El30.AddHours(1));
        Assert.Equal(El30, await CompradoEn());

        await Comprar(n, n.Arroz, 44m, El30.AddHours(2), n.Empresas);
        Assert.Equal(El30.AddHours(2), await CompradoEn()); // la compra es en otro lugar

        await Cambiar(n, new(n.Arroz, El30.AddHours(3)) { Marca = new(EstadoEnLista.PorComprar) });
        Assert.Null(await CompradoEn());
        await Comprar(n, n.Arroz, 44m, El30.AddHours(4));
        Assert.Equal(El30.AddHours(4), await CompradoEn());
    }

    [Fact]
    public void Decir_despues_donde_se_compro_no_la_vuelve_una_compra_nueva()
    {
        LineaDelViaje Comprada(LineaDelViaje antes, int horas, Guid? donde) => antes.Con(
            new(antes.Cosa, El30.AddHours(horas)) { Marca = new(EstadoEnLista.Comprado, ProveedorId: donde) },
            El30.AddDays(1), null).Linea;

        var sinDecir = Comprada(new(Cosa.DeLaTienda(Guid.NewGuid())), 0, null);
        var dicho = Comprada(sinDecir, 1, Guid.NewGuid());

        Assert.Equal(El30, dicho.CompradoEn);
        Assert.Equal(El30.AddHours(2), Comprada(dicho, 2, Guid.NewGuid()).CompradoEn);
    }

    [Fact]
    public async Task El_Proveedor_guarda_su_direccion_de_busqueda_y_corregir_lo_demas_no_la_quita()
    {
        const string direccion = "https://ejemplo.com/{codigo}";
        var n = await Nuevo();
        var socio = new Proveedor(n.Id, n.Socio, "PriceSmart socio", "", "");
        async Task<string?> Guardada() => (await _repositorio.Proveedores(n.Id)).Single(p => p.Id == n.Socio).Busqueda;
        Assert.Null(await Guardada());

        await _repositorio.GuardarProveedor(socio with { Busqueda = direccion });
        Assert.Equal(direccion, await Guardada());
        await _repositorio.GuardarProveedor(socio with { Nota = "Llevar carné" });
        Assert.Equal(direccion, await Guardada());
        await _repositorio.GuardarProveedor(socio with { Busqueda = "" });
        Assert.Null(await Guardada());
    }

    private Task<bool> Confirmar(Tienda n, Cosa cosa, decimal precio, DateTime en) =>
        _repositorio.ConfirmarPrecio(n.Id, new(cosa, n.Socio, precio, en, n.Dueno));

    private Task Entrar(Tienda n, decimal costo, DateOnly fecha) => _repositorio.RegistrarEntrada(
        new(n.Id, Guid.NewGuid(), fecha, "", "", n.Dueno, [new(n.Arroz.ProductoId!.Value, 1m, costo, n.Socio)]));

    private async Task Comprar(Tienda n, Cosa cosa, decimal? precio, DateTime en, Guid? proveedor = null) =>
        await Cambiar(n, new(cosa, en)
        {
            Marca = new(EstadoEnLista.Comprado, cosa.ProductoId is null ? null : 2m, proveedor ?? n.Socio, precio),
        });

    private async Task Cambiar(Tienda n, CambioDeLista cambio) =>
        Assert.Equal(ResultadoDeCambio.Hecho, await _repositorio.CambiarLista(n.Id, Guid.NewGuid(), cambio, false));

    private async Task<Guid> Llego(Tienda n)
    {
        var visto = await _repositorio.PorLlegar(n.Id);
        Assert.Equal(ResultadoDeLlegada.Hecho,
            await _repositorio.CerrarViaje(n.Id, visto.ViajeId!.Value, visto.Huella, new(2027, 1, 1), n.Dueno));
        return visto.ViajeId!.Value;
    }

    private async Task<Cosa> Encargar(Tienda n, Guid? producto = null)
    {
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, El30.AddDays(-1),
            [new(Guid.NewGuid(), producto, "Silla", 2m, 342m, 285m, null, null, EstadoDeLinea.Pendiente)]);
        await _repositorio.CrearEncargo(encargo, false);
        return Cosa.DeEncargo(encargo.Id, encargo.Lineas[0].Id);
    }

    private record Tienda(Guid Id, Guid Dueno, Guid Cliente, Cosa Arroz, Cosa Cafe, Guid Empresas, Guid Socio);

    /// <summary>Con Compras y Códigos del proveedor encendidas.</summary>
    private async Task<Tienda> Nuevo()
    {
        var n = new Tienda(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Cosa.DeLaTienda(Guid.NewGuid()),
            Cosa.DeLaTienda(Guid.NewGuid()), Guid.NewGuid(), Guid.NewGuid());
        await _repositorio.CrearNegocio(new(n.Id, "Tienda Ñandú"), [new(n.Id, n.Dueno, "Ana", Rol.Dueno)]);
        await _repositorio.GuardarFuncion(n.Id, Funcion.Compras, true);
        await _repositorio.GuardarFuncion(n.Id, Funcion.CodigosDelProveedor, true);
        await _repositorio.CrearCliente(new(n.Id, n.Cliente, "Zoila", "5555-9999"), false);
        await _repositorio.CrearProducto(new(n.Id, n.Arroz.ProductoId!.Value, "Arroz", 58m));
        await _repositorio.CrearProducto(new(n.Id, n.Cafe.ProductoId!.Value, "Café", 150m));
        await _repositorio.GuardarProveedor(new(n.Id, n.Empresas, "PriceSmart empresas", "", ""));
        await _repositorio.GuardarProveedor(new(n.Id, n.Socio, "PriceSmart socio", "", ""));
        return n;
    }
}

public class PreciosConfirmadosEnMemoria(EnMemoria almacen) : PreciosConfirmadosPruebas(almacen), IClassFixture<EnMemoria>;

public class PreciosConfirmadosEnPostgres(EnPostgres almacen)
    : PreciosConfirmadosPruebas(almacen), IClassFixture<EnPostgres>;
