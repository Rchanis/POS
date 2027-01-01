using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

/// <summary>El efectivo que sale para un Viaje, sus gastos y los Viajes anteriores.</summary>
public abstract class DineroDelViajePruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2026, 12, 31, 12, 0, 0, DateTimeKind.Utc);
    private static readonly DateOnly Dia = new(2026, 12, 31);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task El_efectivo_y_los_gastos_van_antes_de_comprar_nada_y_abren_el_primer_Viaje()
    {
        var n = await Nuevo();
        Assert.Null(await _repositorio.ViajeAbierto(n.Id));
        var (salida, gasto) = (n.Salida(null, 500.25m), n.Gasto(null, "Gasolina", 150m));

        // Repetidos y a la vez: cada uno queda una sola vez, en el mismo Viaje.
        var respuestas = await Task.WhenAll(Enumerable.Range(0, 8).Select(i => Task.Run(
            () => i % 2 == 0 ? _repositorio.GuardarSalida(salida) : _repositorio.GuardarGasto(gasto))));

        Assert.All(respuestas, Assert.True);
        var viaje = Assert.NotNull(await _repositorio.ViajeAbierto(n.Id));
        var dinero = await _repositorio.DineroDelViaje(n.Id, viaje);
        Assert.Equal([salida with { ViajeId = viaje }], dinero.Salidas);
        Assert.Equal([gasto with { ViajeId = viaje }], dinero.Gastos);
    }

    [Fact]
    public async Task Queda_en_el_Viaje_para_el_que_se_saco_aunque_ya_se_haya_cerrado()
    {
        var n = await Nuevo();
        await Comprar(n, 1m, 48m);
        var cerrado = await Llego(n, Dia);
        var (salida, sinVerViaje) = (n.Salida(cerrado, 500m), n.Salida(null, 20m) with { En = Hoy.AddMinutes(1) });

        Assert.True(await _repositorio.GuardarSalida(salida));
        Assert.True(await _repositorio.GuardarSalida(sinVerViaje)); // no se veía ninguno: es del primero
        Assert.True(await _repositorio.GuardarGasto(n.Gasto(cerrado, "Comida", 60m)));

        var dinero = await _repositorio.DineroDelViaje(n.Id, cerrado);
        Assert.Equal([500m, 20m], dinero.Salidas.Select(s => s.Monto));
        Assert.Equal(["Comida"], dinero.Gastos.Select(g => g.Motivo));
        var abierto = await _repositorio.DineroDelViaje(n.Id, (await _repositorio.ViajeAbierto(n.Id))!.Value);
        Assert.Empty(abierto.Salidas);
        Assert.Empty(abierto.Gastos);
    }

    [Fact]
    public async Task Un_gasto_quitado_no_vuelve_aunque_su_operacion_se_repita()
    {
        var n = await Nuevo();
        var (gasto, otro) = (n.Gasto(null, "Gasolina", 1500m), n.Gasto(null, "Comida", 60m));
        await _repositorio.GuardarGasto(gasto);
        await _repositorio.GuardarGasto(otro);

        Assert.True(await _repositorio.QuitarGasto(n.Id, gasto.Id, Hoy));
        Assert.True(await _repositorio.QuitarGasto(n.Id, gasto.Id, Hoy));
        Assert.True(await _repositorio.GuardarGasto(gasto));
        Assert.False(await _repositorio.QuitarGasto(n.Id, Guid.NewGuid(), Hoy));

        var viaje = (await _repositorio.ViajeAbierto(n.Id))!.Value;
        Assert.Equal(otro.Id, Assert.Single((await _repositorio.DineroDelViaje(n.Id, viaje)).Gastos).Id);
    }

    [Fact]
    public async Task Cada_Negocio_solo_toca_lo_suyo()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var gasto = n.Gasto(null, "Gasolina", 150m);
        await _repositorio.GuardarGasto(gasto);
        var viaje = (await _repositorio.ViajeAbierto(n.Id))!.Value;

        Assert.False(await _repositorio.GuardarSalida(otro.Salida(viaje, 1m)));
        Assert.False(await _repositorio.GuardarGasto(otro.Gasto(viaje, "x", 1m)));
        Assert.False(await _repositorio.QuitarGasto(otro.Id, gasto.Id, Hoy));
        Assert.Empty((await _repositorio.DineroDelViaje(otro.Id, viaje)).Gastos);
        Assert.Empty(await _repositorio.ViajesAnteriores(otro.Id, 50));
        Assert.Single((await _repositorio.DineroDelViaje(n.Id, viaje)).Gastos);
    }

    [Fact]
    public async Task Los_Viajes_anteriores_van_del_mas_nuevo_al_mas_viejo_con_sus_cifras()
    {
        var n = await Nuevo();
        Assert.Empty(await _repositorio.ViajesAnteriores(n.Id, 50));
        await Comprar(n, 6m, 48m);
        await _repositorio.GuardarSalida(n.Salida(await _repositorio.ViajeAbierto(n.Id), 500m));
        var gasto = n.Gasto(await _repositorio.ViajeAbierto(n.Id), "Gasolina", 150m);
        await _repositorio.GuardarGasto(gasto);
        var primero = await Llego(n, Dia);
        await Comprar(n, 1m, null);
        var segundo = await Llego(n, Dia);
        await Comprar(n, 2m, 50m);
        var tarde = await Llego(n, Dia.AddDays(-3)); // se recibió después, pero con otra fecha
        // El abierto no es anterior.
        await _repositorio.GuardarGasto(n.Gasto(await _repositorio.ViajeAbierto(n.Id), "Comida", 9m));

        var viajes = await _repositorio.ViajesAnteriores(n.Id, 50);

        Assert.Equal([(segundo, Dia), (primero, Dia), (tarde, Dia.AddDays(-3))], viajes.Select(v => (v.Id, v.LlegoEl)));
        Assert.Equal([new(Cosa.DeLaTienda(n.Arroz), "Arroz", true, 6m, 48m, 58m, null, null)], viajes[1].Cosas);
        Assert.Equal(500m, Assert.Single(viajes[1].Dinero.Salidas).Monto);
        Assert.Equal([gasto], viajes[1].Dinero.Gastos);
        Assert.Null(Assert.Single(viajes[0].Cosas).Costo);
        Assert.Empty(viajes[0].Dinero.Gastos);
        Assert.Equal([segundo], (await _repositorio.ViajesAnteriores(n.Id, 1)).Select(v => v.Id));
    }

    private async Task Comprar(Tienda n, decimal cantidad, decimal? precio) =>
        Assert.Equal(ResultadoDeCambio.Hecho, await _repositorio.CambiarLista(n.Id, Guid.NewGuid(),
            new(Cosa.DeLaTienda(n.Arroz), Hoy)
            {
                Marca = new(EstadoEnLista.Comprado, cantidad, null, precio),
                ViajeId = await _repositorio.ViajeAbierto(n.Id),
            }, soloSiEstaEncendida: false));

    private async Task<Guid> Llego(Tienda n, DateOnly dia)
    {
        var visto = await _repositorio.PorLlegar(n.Id);
        Assert.Equal(ResultadoDeLlegada.Hecho,
            await _repositorio.CerrarViaje(n.Id, visto.ViajeId!.Value, visto.Huella, dia, n.Dueno));
        return visto.ViajeId.Value;
    }

    private record Tienda(Guid Id, Guid Dueno, Guid Turno, Guid Arroz)
    {
        public SalidaDeEfectivo Salida(Guid? viaje, decimal monto) =>
            new(Id, Guid.NewGuid(), Turno, viaje, monto, Dueno, Hoy);

        public Gasto Gasto(Guid? viaje, string motivo, decimal monto) =>
            new(Id, Guid.NewGuid(), viaje, motivo, monto, Dueno, Hoy);
    }

    /// <summary>Con un Turno abierto en su Caja.</summary>
    private async Task<Tienda> Nuevo()
    {
        var n = new Tienda(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        await _repositorio.CrearNegocio(new(n.Id, "Tienda Ñandú"), [new(n.Id, n.Dueno, "Ana", Rol.Dueno)]);
        await _repositorio.CrearProducto(new(n.Id, n.Arroz, "Arroz", 58m));
        var caja = await _repositorio.RegistrarCaja(n.Id, Guid.NewGuid());
        Assert.Null(await _repositorio.AbrirTurno(new(n.Id, n.Turno, caja.Id, n.Dueno, Hoy, 200m)));
        return n;
    }
}

public class DineroDelViajeEnMemoria(EnMemoria almacen) : DineroDelViajePruebas(almacen), IClassFixture<EnMemoria>;

public class DineroDelViajeEnPostgres(EnPostgres almacen) : DineroDelViajePruebas(almacen), IClassFixture<EnPostgres>;
