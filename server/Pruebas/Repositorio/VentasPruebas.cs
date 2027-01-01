using System.Globalization;
using System.Runtime.CompilerServices;
using System.Text.Json.Nodes;
using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class VentasPruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2027, 1, 9, 15, 30, 0, DateTimeKind.Utc);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_la_Venta_completa_y_repetirla_no_cambia_nada()
    {
        var n = await Nuevo(3240m);
        await _repositorio.CambiarFiado(n.Id, n.Cliente, true, 500.50m);
        await _repositorio.CrearAnticipo(n.Anticipo(1, 1470m), false);
        var venta = n.Venta(2, [0], new(FormaDePago.Anticipo, 1470m), new(FormaDePago.Efectivo, 1500m, 1600m),
            new(FormaDePago.Fiado, 270m));

        foreach (var respuesta in await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
                     () => _repositorio.CrearVenta(venta, yaPaso: false)))))
            Assert.Null(respuesta);

        var encargo = await Leer(n);
        var leida = Assert.Single(encargo.Ventas);
        Assert.Equal(("C1-0002", n.Turno, n.Dueno, Hoy, "Ana"),
            (leida.Numero, leida.TurnoId, leida.VendidaPor, leida.VendidaEn, leida.Usuario));
        Assert.Equal((3240m, 1470m, 270m, 270m), (leida.Total, leida.AnticipoUsado, leida.Fiado, leida.SaldoNuevo));
        Assert.Equal(new LineaVendida(encargo.Lineas[0].Id, 3240m) { Descripcion = "Cosa 0", Cantidad = 1m },
            Assert.Single(leida.Lineas));
        Assert.Equal(venta.Pagos, leida.Pagos);
        Assert.Equal((0m, 0m, 0m), (encargo.Dejado, encargo.Falta, encargo.Sobra));
        var cliente = Assert.Single(await _repositorio.Clientes(n.Id));
        Assert.Equal((true, 500.50m, 270m), (cliente.PuedeFiar, cliente.Limite, cliente.Saldo));
        // Quien registra otra vez ese teléfono recibe al Cliente como está.
        Assert.Equal(cliente, await _repositorio.CrearCliente(new(n.Id, Guid.NewGuid(), "Otra", "5555-9999"), false));
        Assert.Equal(0, await _repositorio.EncargosAbiertos(n.Id));
    }

    [Fact]
    public void Cumple_los_ejemplos_del_Limite_de_Fiado()
    {
        decimal? D(JsonNode? n) => n is null ? null : decimal.Parse(n.GetValue<string>(), CultureInfo.InvariantCulture);
        foreach (var e in JsonNode.Parse(File.ReadAllText(RutaDeEjemplos()))!["limites"]!.AsArray())
        {
            var cliente = new Cliente(Guid.NewGuid(), Guid.NewGuid(), "x", "5") { Limite = D(e!["limite"]), Saldo = D(e["saldo"])!.Value };
            Assert.True(e["pasa"]!.GetValue<bool>() == cliente.PasaDelLimite(D(e["fiar"])!.Value), $"{e["caso"]}");
        }
    }

    private static string RutaDeEjemplos([CallerFilePath] string aqui = "") =>
        Path.Combine(Path.GetDirectoryName(aqui)!, "../../../ejemplos/fiado.json");

    [Fact]
    public async Task Dos_Cajas_a_la_vez_no_usan_dos_veces_el_Anticipo()
    {
        var n = await Nuevo(1000m, 1000m, 1000m, 1000m);
        await _repositorio.CrearAnticipo(n.Anticipo(1, 1000m), false);

        var respuestas = await Task.WhenAll(Enumerable.Range(0, 4).Select(i => Task.Run(
            () => _repositorio.CrearVenta(n.Venta(i + 2, [i], new Pago(FormaDePago.Anticipo, 1000m)), yaPaso: false))));

        Assert.Single(respuestas, r => r is null);
        Assert.Equal(3, respuestas.Count(r => r == "entrega_cambio"));
        Assert.Equal((0m, 3000m), ((await Leer(n)).Dejado, (await Leer(n)).Falta));
    }

    [Fact]
    public async Task Dos_Cajas_a_la_vez_no_entregan_la_misma_linea()
    {
        var n = await Nuevo(500m);

        var respuestas = await Task.WhenAll(Enumerable.Range(1, 6).Select(i => Task.Run(
            () => _repositorio.CrearVenta(n.Venta(i, [0], new Pago(FormaDePago.Efectivo, 500m)), yaPaso: false))));

        Assert.Single(respuestas, r => r is null);
        Assert.Equal(5, respuestas.Count(r => r == "linea_cerrada"));
        Assert.Single((await Leer(n)).Ventas);
    }

    [Fact]
    public async Task Dos_Encargos_del_mismo_Cliente_a_la_vez_no_pasan_los_dos_del_Limite()
    {
        var n = await Nuevo(500m);
        var otro = n with { Encargo = await Anotar(n, 500m) };
        await _repositorio.CambiarFiado(n.Id, n.Cliente, true, 600m);
        await _repositorio.GuardarLimiteBloquea(n.Id, true);

        var respuestas = await Task.WhenAll(new[] { (n, 1), (otro, 2) }.Select(e => Task.Run(
            () => _repositorio.CrearVenta(e.Item1.Venta(e.Item2, [0], new Pago(FormaDePago.Fiado, 500m)), yaPaso: false))));

        Assert.Single(respuestas, r => r == "sobre_el_limite");
        Assert.Equal(500m, Assert.Single(await _repositorio.Clientes(n.Id)).Saldo);
    }

    [Fact]
    public async Task Lo_que_ya_paso_en_dos_Cajas_se_guarda_y_solo_una_vende_la_linea()
    {
        var n = await Nuevo(500m, 300m);
        await _repositorio.CrearAnticipo(n.Anticipo(1, 100m), false);

        // Una parte repetida y otra no: lo que pagó de más por lo repetido es dinero suyo.
        Assert.Null(await _repositorio.CrearVenta(
            n.Venta(2, [0], new(FormaDePago.Anticipo, 100m), new(FormaDePago.Efectivo, 400m)), yaPaso: true));
        Assert.Null(await _repositorio.CrearVenta(
            n.Venta(3, [0, 1], new(FormaDePago.Anticipo, 100m), new(FormaDePago.Efectivo, 250m), new(FormaDePago.Fiado, 450m)),
            yaPaso: true));

        var encargo = await Leer(n);
        Assert.Equal([(true, 500m), (false, 300m)], encargo.Ventas[1].Lineas.Select(l => (l.Repetida, l.Total)));
        Assert.Equal((800m, 50m, 0m), (encargo.Ventas[1].Total, encargo.Ventas[1].AnticipoUsado, encargo.Ventas[1].Fiado));
        Assert.Equal(-50m, encargo.Dejado);
        Assert.Equal(0m, Assert.Single(await _repositorio.Clientes(n.Id)).Saldo);
    }

    [Fact]
    public async Task El_numero_repetido_no_deja_nada_a_medias()
    {
        var n = await Nuevo(500m);
        await _repositorio.CrearAnticipo(n.Anticipo(1, 100m), false);

        Assert.Equal("numero_repetido", await _repositorio.CrearVenta(
            n.Venta(1, [0], new(FormaDePago.Anticipo, 100m), new(FormaDePago.Efectivo, 400m)), yaPaso: true));

        var encargo = await Leer(n);
        Assert.Equal((EstadoDeLinea.Tienda, 100m), (encargo.Lineas[0].Estado, encargo.Dejado));
        Assert.Empty(encargo.Ventas);
    }

    [Fact]
    public async Task Lo_que_sobra_se_devuelve_una_vez_aunque_dos_lo_intenten()
    {
        var n = await Nuevo(500m);
        await _repositorio.CrearAnticipo(n.Anticipo(1, 600m), false);
        await _repositorio.CrearVenta(n.Venta(2, [0], new Pago(FormaDePago.Anticipo, 500m)), yaPaso: false);

        var respuestas = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
            () => _repositorio.DevolverAnticipo(n.Devuelto(100m), soloSiSobra: true))));

        Assert.Equal(5, respuestas.Count(r => r == "devolucion_de_mas"));
        var encargo = await Leer(n);
        Assert.Equal((0m, "Ana"), (encargo.Dejado, Assert.Single(encargo.Devueltos).Usuario));
        Assert.Null(await _repositorio.DevolverAnticipo(encargo.Devueltos[0], soloSiSobra: true)); // la misma
        Assert.Equal("encargo_desconocido", await _repositorio.DevolverAnticipo(
            n.Devuelto(1m) with { EncargoId = Guid.NewGuid() }, soloSiSobra: false));
    }

    [Fact]
    public async Task El_Limite_empieza_en_avisar_y_es_de_cada_Negocio()
    {
        var (n, otro) = (await Nuevo(1m), await Nuevo(1m));
        Assert.False(await _repositorio.LimiteBloquea(n.Id));

        await _repositorio.GuardarLimiteBloquea(n.Id, true);

        Assert.True(await _repositorio.LimiteBloquea(n.Id));
        Assert.False(await _repositorio.LimiteBloquea(otro.Id));
        Assert.False(await _repositorio.CambiarFiado(otro.Id, n.Cliente, true, null));
        await _repositorio.GuardarLimiteBloquea(n.Id, false);
        Assert.False(await _repositorio.LimiteBloquea(n.Id));
    }

    private record DatosDeNegocio(Guid Id, Guid Dueno, Guid Cliente, Guid Turno, Encargo Encargo)
    {
        public Venta Venta(int numero, int[] lineas, params Pago[] pagos) => new(
            Id, Guid.NewGuid(), Encargo.Id, Turno, $"C1-{numero:D4}", Dueno, Hoy.AddMinutes(numero - 2),
            [.. lineas.Select(l => new LineaVendida(Encargo.Lineas[l].Id, Encargo.Lineas[l].Precio))], pagos);

        public Anticipo Anticipo(int numero, decimal monto) => new(
            Id, Guid.NewGuid(), Encargo.Id, Turno, $"C1-{numero:D4}", monto, MetodoDePago.Efectivo, null, null, Dueno, Hoy,
            0m, 0m);

        public AnticipoDevuelto Devuelto(decimal monto) =>
            new(Id, Guid.NewGuid(), Encargo.Id, Turno, monto, MetodoDePago.Efectivo, Dueno, Hoy);
    }

    private async Task<Encargo> Leer(DatosDeNegocio n) =>
        (await _repositorio.Encargos(n.Id)).Single(e => e.Id == n.Encargo.Id);

    private async Task<Encargo> Anotar(DatosDeNegocio n, params decimal[] precios)
    {
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, Hoy,
            [.. precios.Select((p, i) => new LineaDeEncargo(
                Guid.NewGuid(), null, $"Cosa {i}", 1m, p, null, null, null, EstadoDeLinea.Tienda))]);
        await _repositorio.CrearEncargo(encargo, false);
        return encargo;
    }

    /// <summary>Un Turno abierto y un Encargo con una línea por precio, todas en la tienda.</summary>
    private async Task<DatosDeNegocio> Nuevo(params decimal[] precios)
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(negocio, [dueno]);
        var cliente = new Cliente(negocio.Id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        var caja = await _repositorio.RegistrarCaja(negocio.Id, Guid.NewGuid());
        var turno = new Turno(negocio.Id, Guid.NewGuid(), caja.Id, dueno.Id, Hoy, 0m);
        await _repositorio.AbrirTurno(turno);
        var n = new DatosDeNegocio(negocio.Id, dueno.Id, cliente.Id, turno.Id, null!);
        return n with { Encargo = await Anotar(n, precios) };
    }
}

public class VentasEnMemoria(EnMemoria almacen) : VentasPruebas(almacen), IClassFixture<EnMemoria>;

public class VentasEnPostgres(EnPostgres almacen) : VentasPruebas(almacen), IClassFixture<EnPostgres>;
