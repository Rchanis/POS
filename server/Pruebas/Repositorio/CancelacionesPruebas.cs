using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

/// <summary>Cancelar un Encargo: sus líneas, su dinero y lo que entra a Existencias, todo o nada.</summary>
public abstract class CancelacionesPruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2026, 12, 30, 15, 30, 0, DateTimeKind.Utc);
    private static readonly DateOnly Dia = new(2026, 12, 30);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Cancela_solo_lo_abierto_devuelve_lo_dejado_y_repetirlo_no_cambia_nada()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Tienda, null), (300m, EstadoDeLinea.Pendiente, null));
        await Anticipar(n, 1, 700m);
        await Bien(_repositorio.CrearVenta(n.Venta(2, [0], new Pago(FormaDePago.Anticipo, 500m)), yaPaso: false));
        var pedida = n.Cancelar([1], 200m, DestinoDelAnticipo.Devolver, n.Devuelto(200m));

        foreach (var respuesta in await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
                     () => _repositorio.Cancelar(pedida)))))
            Assert.Null(respuesta);

        var encargo = await Leer(n);
        Assert.Equal([EstadoDeLinea.Entregado, EstadoDeLinea.Cancelado], encargo.Lineas.Select(l => l.Estado));
        Assert.Equal((0m, 0m), (encargo.Dejado, encargo.Quedado));
        Assert.Equal((200m, n.Turno, "Ana"), (encargo.Devueltos[0].Monto, encargo.Devueltos[0].TurnoId, encargo.Devueltos[0].Usuario));
        Assert.Equal(pedida.Cancelacion with { Usuario = "Ana" }, encargo.Cancelacion);
        Assert.Single(encargo.Ventas);
        Assert.Equal(0, await _repositorio.EncargosAbiertos(n.Id));
        Assert.Empty(await _repositorio.Entradas(n.Id, 10));
    }

    [Fact]
    public async Task Dos_dispositivos_a_la_vez_no_devuelven_dos_veces()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Tienda, 300m));
        await Anticipar(n, 1, 100m);

        var respuestas = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
            () => _repositorio.Cancelar(n.Cancelar([0], 100m, DestinoDelAnticipo.Devolver, n.Devuelto(100m))))));

        Assert.Single(respuestas, r => r is null);
        Assert.Equal(5, respuestas.Count(r => r == "encargo_cerrado"));
        Assert.Single((await Leer(n)).Devueltos);
        Assert.Equal(1m, Assert.Single(await _repositorio.Existencias(n.Id)).Cantidad);
    }

    [Fact]
    public async Task Cancelar_y_entregar_a_la_vez_solo_hace_uno()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Tienda, 300m));

        var cancelar = Task.Run(() => _repositorio.Cancelar(n.Cancelar([0], 0m, null)));
        var entregar = Task.Run(() => _repositorio.CrearVenta(n.Venta(1, [0], new Pago(FormaDePago.Efectivo, 500m)), yaPaso: false));

        Assert.Single(await Task.WhenAll(cancelar, entregar), r => r is null);
        var encargo = await Leer(n);
        Assert.Equal(encargo.Ventas.Count == 1, encargo.Cancelacion is null);
        Assert.Equal(encargo.Ventas.Count, 1 - (await _repositorio.Existencias(n.Id)).Count);
    }

    [Fact]
    public async Task Dice_que_no_si_ya_no_es_lo_que_se_vio_y_no_guarda_nada()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Tienda, null), (300m, EstadoDeLinea.Pendiente, null));
        await Anticipar(n, 1, 100m);

        foreach (var (pedida, codigo) in new[]
                 {
                     (n.Cancelar([0], 100m, DestinoDelAnticipo.Devolver, n.Devuelto(100m)), "encargo_cambio"),
                     (n.Cancelar([0, 1], 0m, null), "encargo_cambio"),
                     (n.Cancelar([0, 1], 90m, DestinoDelAnticipo.Devolver, n.Devuelto(90m)), "encargo_cambio"),
                     // Por tarjeta no se devuelve lo que no vino por tarjeta.
                     (n.Cancelar([0, 1], 100m, DestinoDelAnticipo.Devolver, n.Devuelto(100m, MetodoDePago.Tarjeta)), "devolucion_de_mas"),
                     (n.Cancelar([0, 1], 100m, DestinoDelAnticipo.Quedarse) with { EsDueno = false }, "cancelar_pide_dueno"),
                 })
            Assert.Equal(codigo, await _repositorio.Cancelar(pedida));

        var encargo = await Leer(n);
        Assert.Equal((100m, null), (encargo.Dejado, encargo.Cancelacion));
        Assert.All(encargo.Lineas, l => Assert.True(l.Estado.Abierta()));
        Assert.Empty(await _repositorio.Existencias(n.Id));
        var ajeno = n.Cancelar([0, 1], 100m, DestinoDelAnticipo.Quedarse);
        Assert.Equal("encargo_desconocido", await _repositorio.Cancelar(
            ajeno with { Cancelacion = ajeno.Cancelacion with { EncargoId = Guid.NewGuid() } }));
    }

    [Fact]
    public async Task Sin_dinero_en_el_Encargo_tambien_cancela_un_Cajero()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Pendiente, null));

        Assert.Null(await _repositorio.Cancelar(n.Cancelar([0], 0m, null) with { EsDueno = false }));

        Assert.Equal(EstadoDeLinea.Cancelado, Assert.Single((await Leer(n)).Lineas).Estado);
    }

    [Fact]
    public async Task Lo_que_ya_llego_entra_a_Existencias_con_su_Costo_y_lo_que_no_era_Producto_queda_por_completar()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Tienda, 40m, true), (342m, EstadoDeLinea.Tienda, null, false),
            (80m, EstadoDeLinea.Comprado, null, false));
        await _repositorio.RegistrarEntrada(new(n.Id, Guid.NewGuid(), Dia, "", "", n.Dueno, [new(n.Arroz, 1m, 50m, null)]));
        var pedida = n.Cancelar([0, 1, 2], 0m, null);

        await Bien(_repositorio.Cancelar(pedida));

        Assert.Equal(new(n.Arroz, 2m, 45m), (await _repositorio.Existencias(n.Id)).Single(e => e.ProductoId == n.Arroz));
        var nuevo = Assert.Single(await _repositorio.Productos(n.Id), p => p.PorCompletar);
        Assert.Equal(("Cosa 1", 342m), (nuevo.Nombre, nuevo.Precio));
        Assert.Equal(new(nuevo.Id, 1m, null, 1m), (await _repositorio.Existencias(n.Id)).Single(e => e.ProductoId == nuevo.Id));
        var entrada = (await _repositorio.Entrada(n.Id, pedida.Cancelacion.Id))!;
        Assert.Equal((Dia, n.Dueno), (entrada.Fecha, entrada.UsuarioId));
        Assert.Equal([new(n.Arroz, 1m, 40m, null), new(nuevo.Id, 1m, null, null)], entrada.Lineas);
        Assert.Equal([1, 2, null], (await Leer(n)).Lineas.Select(l => l.EntradaNumero));
        // Lo que falta está una sola vez en "Entradas sin costo".
        var falta = Assert.Single(await _repositorio.SinCosto(n.Id));
        Assert.Equal((entrada.Id, 2), (falta.EntradaId, falta.Numero));
    }

    [Fact]
    public async Task Lo_que_ya_entro_al_cancelar_no_entra_otra_vez_con_su_Viaje()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Tienda, null, true), (58m, EstadoDeLinea.Tienda, null, true));
        await Comprar(n, 0, 40m);
        await Bien(_repositorio.Cancelar(n.Cancelar([0, 1], 0m, null)));
        // La compra de la otra línea se hizo sin conexión y sube después.
        await Comprar(n, 1, 50m);

        Assert.Equal(0, await _repositorio.CosasCompradas(n.Id));
        var viaje = await _repositorio.PorLlegar(n.Id);
        Assert.All(viaje.Cosas, c => Assert.Equal(Destino.YaEstaba, c.Destino));
        Assert.Equal(ResultadoDeLlegada.Hecho, await _repositorio.CerrarViaje(n.Id, viaje.ViajeId!.Value, viaje.Huella, Dia, n.Dueno));

        // Los dos Costos: el que ya se sabía y el que llegó con el Viaje.
        Assert.Equal(new(n.Arroz, 2m, 45m), Assert.Single(await _repositorio.Existencias(n.Id)));
        Assert.Empty(await _repositorio.SinCosto(n.Id));
        Assert.Null(await _repositorio.Entrada(n.Id, viaje.ViajeId.Value));
        // En la ganancia de ese Viaje cuentan como de la tienda: ya no son para el Cliente.
        Assert.All(await _repositorio.Recibido(n.Id, viaje.ViajeId.Value), c => Assert.True(c.ParaLaTienda));
    }

    [Fact]
    public async Task Cancelar_despues_de_cerrar_el_Viaje_no_cambia_sus_cifras()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Pendiente, null, true));
        await Comprar(n, 0, 40m);
        var viaje = await _repositorio.PorLlegar(n.Id);
        Assert.Equal(ResultadoDeLlegada.Hecho, await _repositorio.CerrarViaje(n.Id, viaje.ViajeId!.Value, viaje.Huella, Dia, n.Dueno));
        var antes = await _repositorio.Recibido(n.Id, viaje.ViajeId.Value);
        Assert.False(Assert.Single(antes).ParaLaTienda);

        await Bien(_repositorio.Cancelar(n.Cancelar([0], 0m, null)));

        Assert.Equal(antes, await _repositorio.Recibido(n.Id, viaje.ViajeId.Value));
        Assert.Equal(new(n.Arroz, 1m, 40m), Assert.Single(await _repositorio.Existencias(n.Id)));
    }

    [Fact]
    public async Task Cancelar_no_es_una_compra_no_quita_el_precio_confirmado_ni_cambia_el_ultimo_precio()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Tienda, 47m, true));
        var socio = Guid.NewGuid();
        await _repositorio.GuardarProveedor(new(n.Id, socio, "PriceSmart socio", "", ""));
        await _repositorio.RegistrarEntrada(new(n.Id, Guid.NewGuid(), Dia.AddDays(-5), "", "", n.Dueno, [new(n.Arroz, 1m, 40m, socio)]));
        Assert.True(await _repositorio.ConfirmarPrecio(n.Id, new(Cosa.DeLaTienda(n.Arroz), socio, 42m, Hoy.AddHours(-1), n.Dueno)));
        var precios = await _repositorio.ProveedoresDeProductos(n.Id);

        await Bien(_repositorio.Cancelar(n.Cancelar([0], 0m, null)));

        Assert.Equal(2m, Assert.Single(await _repositorio.Existencias(n.Id)).Cantidad);
        Assert.Null(Assert.Single(await _repositorio.PreciosConfirmados(n.Id)).Hasta);
        Assert.Equal(precios, await _repositorio.ProveedoresDeProductos(n.Id));
    }

    [Fact]
    public async Task Completar_el_Costo_de_lo_cancelado_tambien_lo_completa_en_su_Viaje()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Pendiente, null, true));
        var proveedor = new Proveedor(n.Id, Guid.NewGuid(), "Socio", "", "");
        await _repositorio.GuardarProveedor(proveedor);
        await Comprar(n, 0, null, proveedor.Id);
        var viaje = await _repositorio.PorLlegar(n.Id);
        await _repositorio.CerrarViaje(n.Id, viaje.ViajeId!.Value, viaje.Huella, Dia.AddDays(-3), n.Dueno);
        await Bien(_repositorio.Cancelar(n.Cancelar([0], 0m, null)));

        var falta = Assert.Single(await _repositorio.SinCosto(n.Id));
        await _repositorio.CompletarCostoDeEntrada(n.Id, falta.EntradaId!.Value, falta.Numero!.Value, 41m);

        Assert.Equal(new(n.Arroz, 1m, 41m), Assert.Single(await _repositorio.Existencias(n.Id)));
        Assert.Equal(41m, Assert.Single(await _repositorio.Recibido(n.Id, viaje.ViajeId.Value)).Costo);
        Assert.Equal(41m, Assert.Single((await Leer(n)).Lineas).Costo);
        var precio = Assert.Single((await _repositorio.ProveedoresDeProductos(n.Id)));
        Assert.Equal((41m, Dia.AddDays(-3)), (precio.UltimoPrecio, precio.UltimoPrecioFecha));
        Assert.Empty(await _repositorio.SinCosto(n.Id));
    }

    [Fact]
    public async Task Una_entrega_sin_conexion_que_llega_despues_se_guarda_y_saca_la_cosa_de_Existencias()
    {
        var n = await Nuevo((58m, EstadoDeLinea.Tienda, 40m, true), (342m, EstadoDeLinea.Tienda, null, false));
        await Anticipar(n, 1, 100m);
        await Bien(_repositorio.Cancelar(n.Cancelar([0, 1], 100m, DestinoDelAnticipo.Devolver, n.Devuelto(100m))));
        var venta = n.Venta(2, [0, 1], new(FormaDePago.Anticipo, 100m), new(FormaDePago.Efectivo, 300m));

        await Bien(_repositorio.CrearVenta(venta, yaPaso: true));
        await Bien(_repositorio.CrearVenta(venta, yaPaso: true));

        var encargo = await Leer(n);
        Assert.All(encargo.Lineas, l => Assert.Equal(EstadoDeLinea.Entregado, l.Estado));
        Assert.Equal((-100m, 100m), (encargo.Dejado, encargo.Falta)); // se devolvió y se usó: falta cobrarlo
        Assert.NotNull(encargo.Cancelacion);
        Assert.All(await _repositorio.Existencias(n.Id), e => Assert.Equal((0m, 0m), (e.Cantidad, e.SinCosto)));
        // El Costo que faltaba se completa sin volver a mover Existencias.
        var falta = Assert.Single(await _repositorio.SinCosto(n.Id));
        await _repositorio.CompletarCostoDeEntrada(n.Id, falta.EntradaId!.Value, falta.Numero!.Value, 300m);
        Assert.All(await _repositorio.Existencias(n.Id), e => Assert.Equal((0m, 0m), (e.Cantidad, e.SinCosto)));
        Assert.Equal([40m, 300m], (await Leer(n)).Lineas.Select(l => l.Costo));
    }

    [Fact]
    public async Task Lo_que_se_queda_la_tienda_queda_aparte_y_un_Anticipo_que_llega_despues_se_debe_devolver()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Pendiente, null));
        await Anticipar(n, 1, 150m);
        await Bien(_repositorio.Cancelar(n.Cancelar([0], 150m, DestinoDelAnticipo.Quedarse)));
        var encargo = await Leer(n);
        Assert.Equal((0m, 150m), (encargo.Dejado, encargo.Quedado));
        Assert.Empty(encargo.Ventas);
        Assert.Empty(encargo.Devueltos);

        await Anticipar(n, 2, 70m);

        encargo = await Leer(n);
        Assert.Equal((70m, 70m, 150m), (encargo.Dejado, encargo.Sobra, encargo.Quedado));
        Assert.Equal("devolucion_de_mas", await _repositorio.DevolverAnticipo(n.Devuelto(70.01m), soloSiSobra: true));
        await Bien(_repositorio.DevolverAnticipo(n.Devuelto(70m), soloSiSobra: true));
        Assert.Equal(0m, (await Leer(n)).Dejado);
    }

    [Fact]
    public async Task El_Saldo_a_favor_sirve_para_otro_Encargo_sin_Puede_fiar_y_dos_Cajas_no_lo_usan_dos_veces()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Pendiente, null));
        await Anticipar(n, 1, 150m);
        await Bien(_repositorio.Cancelar(n.Cancelar([0], 150m, DestinoDelAnticipo.AFavor, n.Devuelto(150m, MetodoDePago.SaldoAFavor))));
        var cliente = Assert.Single(await _repositorio.Clientes(n.Id));
        Assert.Equal((-150m, false), (cliente.Saldo, cliente.PuedeFiar));
        Assert.Equal(0m, (await Leer(n)).Dejado);
        var otro = n with { Encargo = await Anotar(n, [(400m, EstadoDeLinea.Pendiente, null, false)]) };
        var tercero = n with { Encargo = await Anotar(n, [(400m, EstadoDeLinea.Pendiente, null, false)]) };

        var respuestas = await Task.WhenAll(new[] { (otro, 2), (tercero, 3), (otro, 4), (tercero, 5) }.Select(e => Task.Run(
            () => _repositorio.CrearAnticipo(e.Item1.Anticipo(e.Item2, 100m, MetodoDePago.SaldoAFavor), soloSiCabe: true))));

        Assert.Single(respuestas, r => r is null);
        Assert.Equal(3, respuestas.Count(r => r == "saldo_a_favor_no_alcanza"));
        Assert.Equal(-50m, Assert.Single(await _repositorio.Clientes(n.Id)).Saldo);
        var resto = otro.Anticipo(6, 50m, MetodoDePago.SaldoAFavor);
        await Bien(_repositorio.CrearAnticipo(resto, soloSiCabe: true));
        await Bien(_repositorio.CrearAnticipo(resto, soloSiCabe: true)); // repetirlo no lo gasta otra vez
        Assert.Equal(0m, Assert.Single(await _repositorio.Clientes(n.Id)).Saldo);
    }

    [Fact]
    public async Task Lo_pagado_con_Saldo_a_favor_regresa_al_Saldo_a_favor()
    {
        var n = await Nuevo((500m, EstadoDeLinea.Pendiente, null));
        await Anticipar(n, 1, 150m);
        await Bien(_repositorio.Cancelar(n.Cancelar([0], 150m, DestinoDelAnticipo.AFavor, n.Devuelto(150m, MetodoDePago.SaldoAFavor))));
        var otro = n with { Encargo = await Anotar(n, [(400m, EstadoDeLinea.Pendiente, null, false)]) };
        await Bien(_repositorio.CrearAnticipo(otro.Anticipo(2, 150m, MetodoDePago.SaldoAFavor), soloSiCabe: true));
        await Anticipar(otro, 3, 20m);

        Assert.Equal("devolucion_de_mas", await _repositorio.Cancelar(otro.Cancelar([0], 170m, DestinoDelAnticipo.Devolver,
            otro.Devuelto(170m, MetodoDePago.SaldoAFavor))));
        await Bien(_repositorio.Cancelar(otro.Cancelar([0], 170m, DestinoDelAnticipo.Devolver,
            otro.Devuelto(150m, MetodoDePago.SaldoAFavor), otro.Devuelto(20m))));

        Assert.Equal(-150m, Assert.Single(await _repositorio.Clientes(n.Id)).Saldo);
        Assert.Equal(0m, (await Leer(otro)).Dejado);
    }

    private record DatosDeNegocio(Guid Id, Guid Dueno, Guid Cliente, Guid Turno, Guid Arroz, Encargo Encargo)
    {
        public Venta Venta(int numero, int[] lineas, params Pago[] pagos) => new(
            Id, Guid.NewGuid(), Encargo.Id, Turno, $"C1-{numero:D4}", Dueno, Hoy.AddMinutes(numero),
            [.. lineas.Select(l => new LineaVendida(Encargo.Lineas[l].Id, Encargo.Lineas[l].Precio))], pagos);

        public Anticipo Anticipo(int numero, decimal monto, MetodoDePago metodo) => new(
            Id, Guid.NewGuid(), Encargo.Id, Turno, $"C1-{numero:D4}", monto, metodo, null, null, Dueno, Hoy.AddMinutes(numero), 0m, 0m);

        public AnticipoDevuelto Devuelto(decimal monto, MetodoDePago metodo = MetodoDePago.Efectivo) => new(
            Id, Guid.NewGuid(), Encargo.Id, metodo == MetodoDePago.SaldoAFavor ? null : Turno, monto, metodo, Dueno, Hoy);

        public CancelacionPedida Cancelar(int[] lineas, decimal monto, DestinoDelAnticipo? destino, params AnticipoDevuelto[] devueltos) =>
            new(new(Id, Guid.NewGuid(), Encargo.Id, MotivoDeCancelar.YaNoLoQuiere, destino, monto, Dueno, Hoy.AddHours(1)), Dia,
                [.. lineas.Select(l => Encargo.Lineas[l].Id)], devueltos, EsDueno: true);
    }

    private static async Task Bien(Task<string?> respuesta) => Assert.Null(await respuesta);

    private Task Anticipar(DatosDeNegocio n, int numero, decimal monto) =>
        Bien(_repositorio.CrearAnticipo(n.Anticipo(numero, monto, MetodoDePago.Efectivo), soloSiCabe: false));

    private async Task Comprar(DatosDeNegocio n, int linea, decimal? precio, Guid? proveedorId = null) =>
        Assert.Equal(ResultadoDeCambio.Hecho, await _repositorio.CambiarLista(n.Id, Guid.NewGuid(),
            new(Cosa.DeEncargo(n.Encargo.Id, n.Encargo.Lineas[linea].Id), Hoy)
            {
                Marca = new(EstadoEnLista.Comprado, null, proveedorId, precio),
                ViajeId = await _repositorio.ViajeAbierto(n.Id),
            }, soloSiEstaEncendida: false));

    private async Task<Encargo> Leer(DatosDeNegocio n) =>
        (await _repositorio.Encargos(n.Id)).Single(e => e.Id == n.Encargo.Id);

    private Task<DatosDeNegocio> Nuevo(params (decimal Precio, EstadoDeLinea Estado, decimal? Costo)[] lineas) =>
        Nuevo([.. lineas.Select(l => (l.Precio, l.Estado, l.Costo, false))]);

    /// <summary>Un Turno abierto y un Encargo con esas líneas, de una cada una; las marcadas son el Producto Arroz.</summary>
    private async Task<DatosDeNegocio> Nuevo(params (decimal Precio, EstadoDeLinea Estado, decimal? Costo, bool EsArroz)[] lineas)
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(negocio, [dueno]);
        var arroz = new Producto(negocio.Id, Guid.NewGuid(), "Arroz", 58m);
        await _repositorio.CrearProducto(arroz);
        var cliente = new Cliente(negocio.Id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        var caja = await _repositorio.RegistrarCaja(negocio.Id, Guid.NewGuid());
        var turno = new Turno(negocio.Id, Guid.NewGuid(), caja.Id, dueno.Id, Hoy, 0m);
        await _repositorio.AbrirTurno(turno);
        var n = new DatosDeNegocio(negocio.Id, dueno.Id, cliente.Id, turno.Id, arroz.Id, null!);
        return n with { Encargo = await Anotar(n, lineas) };
    }

    private async Task<Encargo> Anotar(
        DatosDeNegocio n, (decimal Precio, EstadoDeLinea Estado, decimal? Costo, bool EsArroz)[] lineas)
    {
        // El Costo solo llega con un Viaje: se compra, se cierra, y queda en la tienda con él.
        var conCosto = lineas.Select(l => l.Costo is not null).ToArray();
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, Hoy,
            [.. lineas.Select((l, i) => new LineaDeEncargo(Guid.NewGuid(), l.EsArroz ? n.Arroz : null, $"Cosa {i}", 1m,
                l.Precio, null, null, null, conCosto[i] ? EstadoDeLinea.Pendiente : l.Estado))]);
        await _repositorio.CrearEncargo(encargo, false);
        if (!conCosto.Contains(true)) return encargo;
        foreach (var (i, linea) in lineas.Index())
            if (linea.Costo is { } costo) await Comprar(n with { Encargo = encargo }, i, costo);
        var viaje = await _repositorio.PorLlegar(n.Id);
        await _repositorio.CerrarViaje(n.Id, viaje.ViajeId!.Value, viaje.Huella, Dia, n.Dueno);
        return encargo;
    }
}

public class CancelacionesEnMemoria(EnMemoria almacen) : CancelacionesPruebas(almacen), IClassFixture<EnMemoria>;

public class CancelacionesEnPostgres(EnPostgres almacen) : CancelacionesPruebas(almacen), IClassFixture<EnPostgres>;
