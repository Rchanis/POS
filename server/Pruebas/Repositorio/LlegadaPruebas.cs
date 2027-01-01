using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

/// <summary>"Llegó" cierra el Viaje: aparta lo de los Clientes y mete lo demás a Existencias, todo o nada.</summary>
public abstract class LlegadaPruebas(IAlmacen almacen)
{
    private static readonly DateTime Ayer = new(2026, 12, 30, 15, 30, 0, DateTimeKind.Utc);
    private static readonly DateOnly Dia = new(2026, 12, 31);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Lo_de_la_tienda_entra_a_Existencias_con_su_Costo_y_actualiza_el_ultimo_precio()
    {
        var n = await Nuevo();
        await Entrar(n, n.Arroz, 2m, 40m, n.Socio, Dia.AddDays(-9));
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 6m, n.Socio, 48m);
        await Comprar(n, Cosa.DeLaTienda(n.Cafe), 1.5m, n.Empresas, 90m);

        var viaje = await Llego(n);

        var entrada = (await _repositorio.Entrada(n.Id, viaje))!;
        Assert.Equal((Dia, n.Dueno), (entrada.Fecha, entrada.UsuarioId));
        Assert.Equivalent(new LineaDeEntrada[] { new(n.Arroz, 6m, 48m, n.Socio), new(n.Cafe, 1.5m, 90m, n.Empresas) }, entrada.Lineas, strict: true);
        // (2 × 40 + 6 × 48) ÷ 8
        Assert.Equal(new(n.Arroz, 8m, 46m), await Hay(n, n.Arroz));
        Assert.Equal(new(n.Cafe, 1.5m, 90m), await Hay(n, n.Cafe));
        Assert.Equal((48m, Dia), await UltimoPrecio(n, n.Arroz, n.Socio));
        Assert.Equal((90m, Dia), await UltimoPrecio(n, n.Cafe, n.Empresas));
    }

    [Fact]
    public async Task Lo_de_un_Encargo_queda_apartado_con_su_propio_Costo_y_no_entra_a_Existencias()
    {
        var n = await Nuevo();
        var (silla, arroz) = (await Encargar(n), await Encargar(n, n.Arroz));
        await Comprar(n, silla, null, n.Socio, 300m);
        await Comprar(n, arroz, null, n.Empresas, 47.50m);

        var viaje = await Llego(n);

        Assert.Equal((EstadoDeLinea.Tienda, 300m), await Linea(n, silla));
        Assert.Equal((EstadoDeLinea.Tienda, 47.50m), await Linea(n, arroz));
        Assert.Empty(await _repositorio.Existencias(n.Id));
        Assert.Null(await _repositorio.Entrada(n.Id, viaje));
        // También lo comprado para un Cliente dice cuánto cobra hoy ese Proveedor.
        Assert.Equal((47.50m, Dia), await UltimoPrecio(n, n.Arroz, n.Empresas));
    }

    [Fact]
    public async Task Lo_de_un_Encargo_cancelado_en_el_camino_entra_a_Existencias()
    {
        var n = await Nuevo();
        var cancelada = await Encargar(n, n.Arroz, EstadoDeLinea.Cancelado);
        await Comprar(n, cancelada, null, n.Socio, 48m);

        await Llego(n);

        Assert.Equal(new(n.Arroz, 2m, 48m), await Hay(n, n.Arroz));
        Assert.Equal((EstadoDeLinea.Cancelado, null), await Linea(n, cancelada));
        Assert.Equal((48m, Dia), await UltimoPrecio(n, n.Arroz, n.Socio));
    }

    [Fact]
    public async Task Lo_cancelado_que_no_era_Producto_se_crea_por_completar()
    {
        var n = await Nuevo();
        await Comprar(n, await Encargar(n, estado: EstadoDeLinea.Cancelado), null, n.Socio, 300m);

        await Llego(n);

        var silla = Assert.Single(await _repositorio.Productos(n.Id), p => p.PorCompletar);
        Assert.Equal(("Silla", 342m), (silla.Nombre, silla.Precio));
        Assert.Equal(new(silla.Id, 2m, 300m), await Hay(n, silla.Id));
    }

    [Theory]
    [InlineData(EstadoDeLinea.Tienda)]
    [InlineData(EstadoDeLinea.Entregado)]
    public async Task Lo_que_ya_estaba_en_la_tienda_no_se_suma_otra_vez_y_solo_guarda_su_Costo(EstadoDeLinea estado)
    {
        var n = await Nuevo();
        var arroz = await Encargar(n, n.Arroz, estado);
        await Comprar(n, arroz, null, n.Socio, 48m);

        var viaje = await Llego(n);

        Assert.Equal((estado, 48m), await Linea(n, arroz));
        Assert.Empty(await _repositorio.Existencias(n.Id));
        Assert.Null(await _repositorio.Entrada(n.Id, viaje));
    }

    [Fact]
    public async Task El_Viaje_cerrado_recuerda_con_que_se_comparo_y_a_cuanto_se_vendia()
    {
        var n = await Nuevo();
        await Entrar(n, n.Arroz, 2m, 40m, n.Socio, Dia.AddDays(-9));
        var (silla, arroz, cancelado) =
            (await Encargar(n), await Encargar(n, n.Arroz), await Encargar(n, n.Arroz, EstadoDeLinea.Cancelado));
        var (deTienda, cafe) = (Cosa.DeLaTienda(n.Arroz), Cosa.DeLaTienda(n.Cafe));
        await Comprar(n, silla, null, n.Socio, 300m);
        await Comprar(n, arroz, null, n.Socio, 47m);
        await Comprar(n, cancelado, null, n.Empresas, 46m);
        await Comprar(n, deTienda, 6m, n.Socio, 48m);
        await Comprar(n, cafe, 1.5m, n.Socio, null);

        var viaje = await Llego(n);
        // Lo que cambia después no cambia lo que se recuerda, salvo el Costo que faltaba.
        await Entrar(n, n.Arroz, 1m, 55m, n.Socio, Dia);
        var falta = Assert.Single(await _repositorio.SinCosto(n.Id));
        await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, falta.Numero!.Value, 90m);

        Assert.Equivalent(new CosaRecibida[]
        {
            new(silla, "Silla", false, 2m, 300m, 342m, 285m, Referencia.CostoEstimado),
            new(arroz, "Silla", false, 2m, 47m, 342m, 40m, Referencia.UltimoPrecio),
            new(cancelado, "Silla", true, 2m, 46m, 58m, 285m, Referencia.CostoEstimado),
            new(deTienda, "Arroz", true, 6m, 48m, 58m, 40m, Referencia.UltimoPrecio),
            new(cafe, "Café", true, 1.5m, 90m, 150m, null, null),
        }, await _repositorio.Recibido(n.Id, viaje), strict: true);
        Assert.Empty(await _repositorio.Recibido(n.Id, Guid.NewGuid()));
    }

    [Fact]
    public async Task Cierra_el_Viaje_y_abre_el_siguiente_vacio()
    {
        var n = await Nuevo();
        Assert.Null(await _repositorio.ViajeAbierto(n.Id));
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 6m, null, 48m);

        var viaje = await Llego(n);

        Assert.NotEqual(viaje, Assert.NotNull(await _repositorio.ViajeAbierto(n.Id)));
        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(0, await _repositorio.CosasCompradas(n.Id));
        Assert.Empty((await _repositorio.PorLlegar(n.Id)).Cosas);
    }

    [Fact]
    public async Task Lo_que_no_se_compro_queda_para_el_siguiente_sin_la_marca()
    {
        var n = await Nuevo();
        var (silla, mesa) = (await Encargar(n), await Encargar(n));
        await Comprar(n, mesa, null, null, 1m);
        // No había: sigue pendiente, y como no es Producto solo aquí se sabe dónde comprarla.
        await Cambiar(n, new(silla, Ayer) { Marca = new(EstadoEnLista.NoHabia), ProveedorId = n.Socio });
        // Agregado a mano y no comprado: si se olvidara, nadie lo volvería a pedir.
        await Cambiar(n, new(Cosa.DeLaTienda(n.Cafe), Ayer) { DeLaTienda = new(3m, true), ProveedorId = n.Empresas });
        // Con Proveedor habitual, el cambio era solo de este Viaje, igual que la Cantidad.
        await _repositorio.PonerProveedorHabitual(n.Id, n.Arroz, n.Socio);
        await Cambiar(n, new(Cosa.DeLaTienda(n.Arroz), Ayer) { DeLaTienda = new(9m, false), ProveedorId = n.Empresas });

        await Llego(n);

        var lineas = await _repositorio.LineasDelViaje(n.Id);
        Assert.Equal(2, lineas.Count);
        Assert.Equal(new LineaDelViaje(silla) { ProveedorId = n.Socio, ProveedorEn = Ayer }, lineas.Single(l => l.Cosa == silla));
        Assert.Equal(
            new LineaDelViaje(Cosa.DeLaTienda(n.Cafe)) { ProveedorId = n.Empresas, ProveedorEn = Ayer, DeLaTienda = new(3m, true), DeLaTiendaEn = Ayer },
            lineas.Single(l => l.Cosa.ProductoId == n.Cafe));
        Assert.Equal((EstadoDeLinea.Pendiente, null), await Linea(n, silla));
    }

    [Fact]
    public async Task Lo_agregado_a_mano_que_si_se_compro_no_vuelve_a_la_lista()
    {
        var n = await Nuevo();
        await Cambiar(n, new(Cosa.DeLaTienda(n.Cafe), Ayer) { DeLaTienda = new(3m, true), ProveedorId = n.Socio });
        await Comprar(n, Cosa.DeLaTienda(n.Cafe), 3m, n.Socio, 90m);

        await Llego(n);

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
    }

    [Fact]
    public async Task Repetirlo_no_duplica_y_con_algo_distinto_lo_dice()
    {
        var n = await Nuevo();
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 6m, n.Socio, 48m);
        var visto = await _repositorio.PorLlegar(n.Id);

        Assert.Equal(ResultadoDeLlegada.Hecho, await Cerrar(n, visto));
        var siguiente = await _repositorio.ViajeAbierto(n.Id);
        Assert.Equal(ResultadoDeLlegada.Hecho, await Cerrar(n, visto));
        Assert.Equal(ResultadoDeLlegada.YaCerrado,
            await _repositorio.CerrarViaje(n.Id, visto.ViajeId!.Value, "otra cosa", Dia, n.Dueno));

        Assert.Equal(6m, (await Hay(n, n.Arroz)).Cantidad);
        Assert.Single(await _repositorio.Entradas(n.Id, 50));
        Assert.Equal(siguiente, await _repositorio.ViajeAbierto(n.Id));
    }

    [Fact]
    public async Task Si_la_lista_cambio_despues_de_verla_no_cierra_nada()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Comprar(n, silla, null, n.Socio, 300m);
        var arroz = Cosa.DeLaTienda(n.Arroz);
        CambioDeLista[] cambios =
        [
            Compra(arroz, 6m, n.Socio, null, 1), // otra cosa
            Compra(arroz, 7m, n.Socio, null, 2), // la Cantidad
            Compra(arroz, 7m, n.Socio, 48m, 3), // el precio
            Compra(arroz, 7m, n.Empresas, 48m, 4), // el Proveedor
            new(arroz, Ayer.AddMinutes(5)) { Marca = new(EstadoEnLista.NoHabia) },
        ];

        foreach (var cambio in cambios)
        {
            var visto = await _repositorio.PorLlegar(n.Id);
            await Cambiar(n, cambio);
            Assert.Equal(ResultadoDeLlegada.Cambio, await Cerrar(n, visto));
        }
        var antesDeLlegar = await _repositorio.PorLlegar(n.Id);
        await _repositorio.MarcarLlego(n.Id, silla.EncargoId!.Value, silla.LineaId!.Value);
        Assert.Equal(ResultadoDeLlegada.Cambio, await Cerrar(n, antesDeLlegar));

        Assert.Empty(await _repositorio.Entradas(n.Id, 50));
        Assert.Equal((EstadoDeLinea.Tienda, null), await Linea(n, silla));
        Assert.Equal(antesDeLlegar.ViajeId, await _repositorio.ViajeAbierto(n.Id));
    }

    [Fact]
    public async Task Sin_nada_comprado_o_de_otro_Negocio_no_hace_nada()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        await Cambiar(n, new(Cosa.DeLaTienda(n.Arroz), Ayer) { DeLaTienda = new(3m, true) });
        await Comprar(otro, Cosa.DeLaTienda(otro.Arroz), 6m, null, 48m);
        var (vacio, ajeno) = (await _repositorio.PorLlegar(n.Id), await _repositorio.PorLlegar(otro.Id));

        Assert.Equal(ResultadoDeLlegada.NadaEnCamino, await Cerrar(n, vacio));
        Assert.Equal(ResultadoDeLlegada.NoExiste, await Cerrar(n, ajeno));

        Assert.Equal(vacio.ViajeId, await _repositorio.ViajeAbierto(n.Id));
        Assert.Equal(ajeno.ViajeId, await _repositorio.ViajeAbierto(otro.Id));
    }

    [Fact]
    public async Task Si_algo_falla_no_queda_nada_a_medias()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Comprar(n, silla, null, n.Socio, 300m);
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 6m, n.Socio, 48m);
        var visto = await _repositorio.PorLlegar(n.Id);
        // Ya hay una Entrada con el id que usaría el Viaje.
        await _repositorio.RegistrarEntrada(new(n.Id, visto.ViajeId!.Value, Dia, "", "", n.Dueno, [new(n.Cafe, 1m, 1m, null)]));

        await Assert.ThrowsAnyAsync<Exception>(() => Cerrar(n, visto));

        Assert.Equal((EstadoDeLinea.Comprado, null), await Linea(n, silla));
        Assert.Equal(n.Cafe, Assert.Single(await _repositorio.Existencias(n.Id)).ProductoId);
        Assert.Equal(visto.ViajeId, await _repositorio.ViajeAbierto(n.Id));
    }

    // Lo que se completa después.

    [Fact]
    public async Task Sin_precio_suben_las_Existencias_y_queda_en_Entradas_sin_costo()
    {
        var n = await Nuevo();
        await Entrar(n, n.Arroz, 10m, 8m, n.Socio, Dia.AddDays(-9));
        var silla = await Encargar(n);
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 5m, n.Socio, null);
        await Comprar(n, silla, null, n.Empresas, null);

        var viaje = await Llego(n);

        Assert.Equal(new(n.Arroz, 15m, 8m, 5m), await Hay(n, n.Arroz));
        Assert.Equal((8m, Dia.AddDays(-9)), await UltimoPrecio(n, n.Arroz, n.Socio));
        var sinCosto = await _repositorio.SinCosto(n.Id);
        Assert.Equivalent(new SinCosto[]
        {
            new(viaje, 1, null, null, "Arroz", 5m, n.Socio, Dia),
            new(null, null, silla.EncargoId, silla.LineaId, "Silla", 2m, n.Empresas, Dia),
        }, sinCosto, strict: true);
        Assert.Empty(await _repositorio.SinCosto((await Nuevo()).Id));
    }

    [Fact]
    public async Task Completar_el_Costo_promedia_con_lo_que_habia_sin_contar_dos_veces_lo_que_entro()
    {
        var n = await Nuevo();
        await Entrar(n, n.Arroz, 10m, 8m, null, Dia.AddDays(-9));
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 5m, n.Socio, null);
        var viaje = await Llego(n);

        Assert.Equal(ResultadoDeCosto.Hecho, await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 11m));
        Assert.Equal(ResultadoDeCosto.Hecho, await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 11m));
        Assert.Equal(ResultadoDeCosto.YaTiene, await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 12m));
        Assert.Equal(ResultadoDeCosto.NoExiste, await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 2, 12m));

        // (10 × 8 + 5 × 11) ÷ 15
        Assert.Equal(new(n.Arroz, 15m, 9m), await Hay(n, n.Arroz));
        Assert.Equal(11m, Assert.Single((await _repositorio.Entrada(n.Id, viaje))!.Lineas).Costo);
        Assert.Equal((11m, Dia), await UltimoPrecio(n, n.Arroz, n.Socio));
        Assert.Empty(await _repositorio.SinCosto(n.Id));
    }

    [Fact]
    public async Task Lo_que_entra_mientras_falta_un_Costo_no_cuenta_lo_que_no_tiene()
    {
        var n = await Nuevo();
        await Entrar(n, n.Arroz, 10m, 5m, null, Dia.AddDays(-9));
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 10m, null, null);
        var viaje = await Llego(n);

        await Entrar(n, n.Arroz, 10m, 8m, null, Dia);
        // (10 × 5 + 10 × 8) ÷ 20
        Assert.Equal((30m, 6.50m), await CantidadYCosto(n, n.Arroz));

        await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 2m);
        // (10 × 5 + 10 × 8 + 10 × 2) ÷ 30
        Assert.Equal((30m, 5m), await CantidadYCosto(n, n.Arroz));
    }

    [Fact]
    public async Task Lo_comprado_para_un_Cliente_y_para_la_tienda_deja_un_solo_ultimo_precio()
    {
        var n = await Nuevo();
        await Comprar(n, await Encargar(n, n.Arroz), null, n.Socio, 10m);
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 1m, n.Socio, 12m);

        await Llego(n);

        Assert.Equal((10m, Dia), await UltimoPrecio(n, n.Arroz, n.Socio));
    }

    [Fact]
    public async Task Completar_un_Producto_que_no_tenia_Costo_lo_estrena()
    {
        var n = await Nuevo();
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 5m, null, null);
        var viaje = await Llego(n);
        Assert.Equal(new(n.Arroz, 5m, null, 5m), await Hay(n, n.Arroz));

        await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 11m);

        Assert.Equal(new(n.Arroz, 5m, 11m), await Hay(n, n.Arroz));
    }

    [Fact]
    public async Task Completar_tarde_no_pisa_un_precio_mas_nuevo_de_ese_Proveedor()
    {
        var n = await Nuevo();
        var encargado = await Encargar(n, n.Cafe);
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 5m, n.Socio, null);
        await Comprar(n, encargado, null, n.Socio, null);
        var viaje = await Llego(n);
        await Entrar(n, n.Arroz, 1m, 50m, n.Socio, Dia.AddDays(1));
        await Entrar(n, n.Cafe, 1m, 95m, n.Socio, Dia.AddDays(1));

        await _repositorio.CompletarCostoDeEntrada(n.Id, viaje, 1, 11m);
        await _repositorio.CompletarCostoDeEncargo(n.Id, encargado.EncargoId!.Value, encargado.LineaId!.Value, 80m);

        Assert.Equal((50m, Dia.AddDays(1)), await UltimoPrecio(n, n.Arroz, n.Socio));
        Assert.Equal((95m, Dia.AddDays(1)), await UltimoPrecio(n, n.Cafe, n.Socio));
    }

    [Fact]
    public async Task Completar_lo_apartado_guarda_su_Costo_y_el_ultimo_precio_sin_tocar_Existencias()
    {
        var n = await Nuevo();
        var (arroz, pendiente) = (await Encargar(n, n.Arroz), await Encargar(n));
        await Comprar(n, arroz, null, n.Socio, null);
        await Llego(n);
        Task<ResultadoDeCosto> Completar(Cosa cosa, decimal costo) =>
            _repositorio.CompletarCostoDeEncargo(n.Id, cosa.EncargoId!.Value, cosa.LineaId!.Value, costo);

        Assert.Equal(ResultadoDeCosto.Hecho, await Completar(arroz, 47m));
        Assert.Equal(ResultadoDeCosto.Hecho, await Completar(arroz, 47m));
        Assert.Equal(ResultadoDeCosto.YaTiene, await Completar(arroz, 48m));
        Assert.Equal(ResultadoDeCosto.NoExiste, await Completar(pendiente, 48m));

        Assert.Equal((EstadoDeLinea.Tienda, 47m), await Linea(n, arroz));
        Assert.Equal((47m, Dia), await UltimoPrecio(n, n.Arroz, n.Socio));
        Assert.Empty(await _repositorio.Existencias(n.Id));
        Assert.Empty(await _repositorio.SinCosto(n.Id));
    }

    [Fact]
    public async Task Lo_que_llego_en_el_Viaje_se_entrega_y_su_Costo_se_puede_completar_despues()
    {
        var n = await Nuevo();
        var silla = await Encargar(n, n.Arroz);
        await Comprar(n, silla, null, n.Socio, null);
        await Llego(n);
        var caja = await _repositorio.RegistrarCaja(n.Id, Guid.NewGuid());
        var turno = new Turno(n.Id, Guid.NewGuid(), caja.Id, n.Dueno, Ayer, 0m);
        await _repositorio.AbrirTurno(turno);

        Assert.Null(await _repositorio.CrearVenta(new(n.Id, Guid.NewGuid(), silla.EncargoId!.Value, turno.Id, "C1-0001",
            n.Dueno, Ayer, [new(silla.LineaId!.Value, 342m)], [new(FormaDePago.Efectivo, 684m)]), yaPaso: false));
        Assert.Equal((EstadoDeLinea.Entregado, null), await Linea(n, silla));

        Assert.Equal(ResultadoDeCosto.Hecho, await _repositorio.CompletarCostoDeEncargo(
            n.Id, silla.EncargoId.Value, silla.LineaId.Value, 290m));

        var encargo = Assert.Single(await _repositorio.Encargos(n.Id));
        var vendida = Assert.Single(Assert.Single(encargo.Ventas).Lineas);
        Assert.Equal((EstadoDeLinea.Entregado, 290m), await Linea(n, silla));
        Assert.Equal((encargo.Lineas[0].Id, 342m), (vendida.Id, vendida.Precio));
        Assert.Empty(await _repositorio.Existencias(n.Id));
    }

    // Lo que se marcó en un Viaje que ya se cerró y sube tarde.

    [Fact]
    public async Task Una_compra_del_Viaje_cerrado_que_no_iba_no_cae_en_el_siguiente()
    {
        var n = await Nuevo();
        var silla = await Encargar(n);
        await Comprar(n, Cosa.DeLaTienda(n.Cafe), 1m, null, null);
        var viaje = await Llego(n);

        Assert.Equal(ResultadoDeCambio.ViajeCerrado, await Cambiar(n, Compra(silla, null, null, 300m) with { ViajeId = viaje }));
        // Sin Viaje: el dispositivo lo marcó antes de conocer el primero.
        Assert.Equal(ResultadoDeCambio.ViajeCerrado, await Cambiar(n, Compra(Cosa.DeLaTienda(n.Arroz), 2m, null, null)));

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal((EstadoDeLinea.Pendiente, null), await Linea(n, silla));
    }

    [Fact]
    public async Task Una_compra_que_ya_entro_no_cuenta_dos_veces_y_si_trae_otro_dato_lo_dice()
    {
        var n = await Nuevo();
        var arroz = Cosa.DeLaTienda(n.Arroz);
        await Comprar(n, arroz, 6m, n.Socio, null);
        var viaje = await Llego(n);

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Compra(arroz, 6m, n.Socio, null, 9) with { ViajeId = viaje }));
        Assert.Equal(ResultadoDeCambio.YaEntro, await Cambiar(n, Compra(arroz, 6m, n.Socio, 48m, 9) with { ViajeId = viaje }));
        // Como en el Viaje abierto, otro precio más viejo no se pierde en silencio; sin precio no dice nada nuevo.
        Assert.Equal(ResultadoDeCambio.YaEntro, await Cambiar(n, Compra(arroz, 6m, n.Socio, 48m, -9) with { ViajeId = viaje }));
        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, Compra(arroz, 5m, n.Socio, null, -9) with { ViajeId = viaje }));
        // Quitarla de comprado cuando ya entró tampoco se pierde en silencio, salvo que la compra sea más nueva.
        var quitar = new CambioDeLista(arroz, Ayer.AddMinutes(9)) { Marca = new(EstadoEnLista.NoHabia), ViajeId = viaje };
        Assert.Equal(ResultadoDeCambio.YaEntro, await Cambiar(n, quitar));
        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, quitar with { En = Ayer.AddMinutes(-9) }));

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
        Assert.Equal(6m, (await Hay(n, n.Arroz)).Cantidad);
    }

    [Fact]
    public async Task Lo_que_solo_era_un_plan_pasa_al_Viaje_abierto_si_no_se_compro()
    {
        var n = await Nuevo();
        var (arroz, cafe) = (Cosa.DeLaTienda(n.Arroz), Cosa.DeLaTienda(n.Cafe));
        await Comprar(n, arroz, 6m, null, null);
        var viaje = await Llego(n);

        foreach (var cosa in new[] { arroz, cafe })
            Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, new(cosa, Ayer)
            {
                ViajeId = viaje,
                Marca = cosa == cafe ? new(EstadoEnLista.NoHabia) : null,
                DeLaTienda = new(3m, true),
            }));

        Assert.Equal(new LineaDelViaje(cafe) { DeLaTienda = new(3m, true), DeLaTiendaEn = Ayer },
            Assert.Single(await _repositorio.LineasDelViaje(n.Id)));
    }

    [Fact]
    public async Task Un_cambio_que_era_solo_del_Viaje_cerrado_no_cae_en_el_siguiente()
    {
        var n = await Nuevo();
        await _repositorio.PonerProveedorHabitual(n.Id, n.Arroz, n.Socio);
        await Comprar(n, Cosa.DeLaTienda(n.Cafe), 1m, null, null);
        var viaje = await Llego(n);

        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n, new(Cosa.DeLaTienda(n.Arroz), Ayer)
        {
            ViajeId = viaje,
            DeLaTienda = new(20m, false),
            ProveedorId = n.Empresas,
        }));

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
    }

    [Fact]
    public async Task Repetir_un_cambio_ya_aplicado_despues_de_cerrar_no_hace_nada()
    {
        var n = await Nuevo();
        var (operacion, compra) = (Guid.NewGuid(), Compra(Cosa.DeLaTienda(n.Arroz), 6m, null, 48m));
        await _repositorio.CambiarLista(n.Id, operacion, compra, false);
        await Llego(n);

        Assert.Equal(ResultadoDeCambio.Hecho, await _repositorio.CambiarLista(n.Id, operacion, compra, false));

        Assert.Empty(await _repositorio.LineasDelViaje(n.Id));
    }

    // A la vez.

    [Fact]
    public async Task Dos_dispositivos_a_la_vez_hacen_una_sola_Entrada()
    {
        for (var vuelta = 0; vuelta < 10; vuelta++)
        {
            var n = await Nuevo();
            var silla = await Encargar(n);
            await Comprar(n, silla, null, null, 300m);
            await Comprar(n, Cosa.DeLaTienda(n.Arroz), 6m, n.Socio, 48m);
            var visto = await _repositorio.PorLlegar(n.Id);

            var todos = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => Task.Run(() => Cerrar(n, visto))));

            Assert.All(todos, r => Assert.Equal(ResultadoDeLlegada.Hecho, r));
            Assert.Equal(new(n.Arroz, 6m, 48m), await Hay(n, n.Arroz));
            Assert.Single(await _repositorio.Entradas(n.Id, 50));
            Assert.Equal((EstadoDeLinea.Tienda, 300m), await Linea(n, silla));
        }
    }

    [Fact]
    public async Task Marcar_mientras_se_cierra_nunca_pierde_ni_duplica_la_compra()
    {
        for (var vuelta = 0; vuelta < 30; vuelta++)
        {
            var n = await Nuevo();
            await Comprar(n, Cosa.DeLaTienda(n.Cafe), 1m, n.Socio, 90m);
            var visto = await _repositorio.PorLlegar(n.Id);
            var compra = Compra(Cosa.DeLaTienda(n.Arroz), 6m, n.Socio, 48m) with { ViajeId = visto.ViajeId };

            var cerrar = Task.Run(() => Cerrar(n, visto));
            var marcar = Task.Run(() => Cambiar(n, compra));

            // O se cerró lo que se vio y la compra lo dice, o la compra entró y se vuelve a revisar.
            Assert.Contains((await cerrar, await marcar), new[]
            {
                (ResultadoDeLlegada.Hecho, ResultadoDeCambio.ViajeCerrado),
                (ResultadoDeLlegada.Cambio, ResultadoDeCambio.Hecho),
            });
            if (await marcar == ResultadoDeCambio.Hecho) await Llego(n);
            Assert.Equal(await marcar == ResultadoDeCambio.Hecho ? 2 : 1, (await _repositorio.Existencias(n.Id)).Count);
        }
    }

    [Fact]
    public async Task Llego_Entradas_y_Costos_a_la_vez_no_se_traban_y_cuentan_todos()
    {
        var n = await Nuevo();
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 1m, n.Socio, null);
        var anterior = await Llego(n);
        await Comprar(n, await Encargar(n, n.Cafe), null, n.Empresas, 90m);
        await Comprar(n, await Encargar(n, n.Arroz), null, n.Empresas, 40m);
        await Comprar(n, Cosa.DeLaTienda(n.Arroz), 1m, n.Socio, 40m);
        await Comprar(n, Cosa.DeLaTienda(n.Cafe), 1m, n.Socio, 90m);
        var visto = await _repositorio.PorLlegar(n.Id);

        await Task.WhenAll(Enumerable.Range(0, 20).Select(i => Task.Run(async () =>
        {
            if (i == 7) Assert.Equal(ResultadoDeLlegada.Hecho, await Cerrar(n, visto));
            else if (i == 8) Assert.Equal(ResultadoDeCosto.Hecho, await _repositorio.CompletarCostoDeEntrada(n.Id, anterior, 1, 40m));
            else await _repositorio.RegistrarEntrada(new(n.Id, Guid.NewGuid(), Dia, "", "", n.Dueno,
                i % 2 == 0
                    ? [new(n.Arroz, 1m, 40m, n.Empresas), new(n.Cafe, 1m, 90m, n.Socio)]
                    : [new(n.Cafe, 1m, 90m, n.Empresas), new(n.Arroz, 1m, 40m, n.Socio)]));
        })));

        Assert.Equal(new(n.Arroz, 20m, 40m), await Hay(n, n.Arroz));
        Assert.Equal(new(n.Cafe, 19m, 90m), await Hay(n, n.Cafe));
    }

    private static CambioDeLista Compra(Cosa cosa, decimal? cantidad, Guid? proveedor, decimal? precio, int minutos = 0) =>
        new(cosa, Ayer.AddMinutes(minutos)) { Marca = new(EstadoEnLista.Comprado, cantidad, proveedor, precio) };

    /// <summary>En el Viaje abierto.</summary>
    private async Task Comprar(Tienda n, Cosa cosa, decimal? cantidad, Guid? proveedor, decimal? precio) =>
        Assert.Equal(ResultadoDeCambio.Hecho, await Cambiar(n,
            Compra(cosa, cantidad, proveedor, precio) with { ViajeId = await _repositorio.ViajeAbierto(n.Id) }));

    private Task<ResultadoDeCambio> Cambiar(Tienda n, CambioDeLista cambio) =>
        _repositorio.CambiarLista(n.Id, Guid.NewGuid(), cambio, soloSiEstaEncendida: false);

    private Task<ResultadoDeLlegada> Cerrar(Tienda n, PorLlegar visto) =>
        _repositorio.CerrarViaje(n.Id, visto.ViajeId!.Value, visto.Huella, Dia, n.Dueno);

    /// <summary>Cierra lo que hay. Devuelve el Viaje que se cerró.</summary>
    private async Task<Guid> Llego(Tienda n)
    {
        var visto = await _repositorio.PorLlegar(n.Id);
        Assert.Equal(ResultadoDeLlegada.Hecho, await Cerrar(n, visto));
        return visto.ViajeId!.Value;
    }

    private Task Entrar(Tienda n, Guid producto, decimal cantidad, decimal costo, Guid? proveedor, DateOnly fecha) =>
        _repositorio.RegistrarEntrada(new(n.Id, Guid.NewGuid(), fecha, "", "", n.Dueno, [new(producto, cantidad, costo, proveedor)]));

    private async Task<Existencias> Hay(Tienda n, Guid producto) =>
        (await _repositorio.Existencias(n.Id)).Single(e => e.ProductoId == producto);

    private async Task<(decimal, decimal?)> CantidadYCosto(Tienda n, Guid producto)
    {
        var hay = await Hay(n, producto);
        return (hay.Cantidad, hay.Costo);
    }

    private async Task<(decimal?, DateOnly?)> UltimoPrecio(Tienda n, Guid producto, Guid proveedor)
    {
        var suyo = (await _repositorio.ProveedoresDeProductos(n.Id)).Single(p => (p.ProductoId, p.ProveedorId) == (producto, proveedor));
        return (suyo.UltimoPrecio, suyo.UltimoPrecioFecha);
    }

    private async Task<(EstadoDeLinea, decimal?)> Linea(Tienda n, Cosa cosa)
    {
        var linea = (await _repositorio.Encargos(n.Id)).Single(e => e.Id == cosa.EncargoId).Lineas.Single(l => l.Id == cosa.LineaId);
        return (linea.Estado, linea.Costo);
    }

    /// <summary>Dos de algo, a Q342.</summary>
    private async Task<Cosa> Encargar(Tienda n, Guid? producto = null, EstadoDeLinea estado = EstadoDeLinea.Pendiente)
    {
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, Ayer,
            [new(Guid.NewGuid(), producto, "Silla", 2m, 342m, 285m, null, null, estado)]);
        await _repositorio.CrearEncargo(encargo, false);
        return Cosa.DeEncargo(encargo.Id, encargo.Lineas[0].Id);
    }

    private record Tienda(Guid Id, Guid Dueno, Guid Cliente, Guid Arroz, Guid Cafe, Guid Empresas, Guid Socio);

    private async Task<Tienda> Nuevo()
    {
        var n = new Tienda(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await _repositorio.CrearNegocio(new(n.Id, "Tienda Ñandú"), [new(n.Id, n.Dueno, "Ana", Rol.Dueno)]);
        await _repositorio.CrearCliente(new(n.Id, n.Cliente, "Zoila", "5555-9999"), false);
        await _repositorio.CrearProducto(new(n.Id, n.Arroz, "Arroz", 58m));
        await _repositorio.CrearProducto(new(n.Id, n.Cafe, "Café", 150m));
        await _repositorio.GuardarProveedor(new(n.Id, n.Empresas, "PriceSmart empresas", "", ""));
        await _repositorio.GuardarProveedor(new(n.Id, n.Socio, "PriceSmart socio", "", ""));
        return n;
    }
}

public class LlegadaEnMemoria(EnMemoria almacen) : LlegadaPruebas(almacen), IClassFixture<EnMemoria>;

public class LlegadaEnPostgres(EnPostgres almacen) : LlegadaPruebas(almacen), IClassFixture<EnPostgres>;
