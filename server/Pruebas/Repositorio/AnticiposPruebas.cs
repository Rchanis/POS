using System.Globalization;
using System.Text.Json.Nodes;
using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

public abstract class AnticiposPruebas(IAlmacen almacen)
{
    private static readonly DateTime Hoy = new(2027, 1, 9, 15, 30, 0, DateTimeKind.Utc);

    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Cada_dispositivo_recibe_su_propia_serie_y_repetir_devuelve_la_misma()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var ids = Enumerable.Range(0, 8).Select(_ => Guid.NewGuid()).ToArray();

        var cajas = await Task.WhenAll(ids.Select(id => Task.Run(() => _repositorio.RegistrarCaja(n.Id, id))));

        Assert.Equal(Enumerable.Range(2, 8).Select(i => $"C{i}"), cajas.Select(c => c.Serie).Order());
        Assert.Equal(cajas[3], await _repositorio.RegistrarCaja(n.Id, ids[3]));
        Assert.Equal(("C1", "Caja 1"), (n.Caja.Serie, n.Caja.Nombre));
        Assert.Equal("C1", otro.Caja.Serie);
    }

    [Fact]
    public async Task Una_Caja_tiene_a_lo_mas_un_Turno_abierto()
    {
        var n = await Nuevo();
        var turnos = Enumerable.Range(0, 6).Select(_ => n.Turno()).ToArray();

        var respuestas = await Task.WhenAll(turnos.Select(t => Task.Run(() => _repositorio.AbrirTurno(t))));

        Assert.Equal(5, respuestas.Count(r => r == "turno_abierto"));
        var abierto = turnos[Array.IndexOf(respuestas, null)];
        Assert.Null(await _repositorio.AbrirTurno(abierto)); // repetirlo no es abrir otro
        Assert.Equal(abierto with { Serie = "C1" }, await _repositorio.Turno(n.Id, abierto.Id));

        var deOtra = n.Turno() with { CajaId = (await _repositorio.RegistrarCaja(n.Id, Guid.NewGuid())).Id };
        Assert.Null(await _repositorio.AbrirTurno(deOtra));
        Assert.Equal("caja_desconocida", await _repositorio.AbrirTurno(n.Turno() with { CajaId = Guid.NewGuid() }));
    }

    [Fact]
    public async Task El_Corte_cierra_el_Turno_y_no_se_edita()
    {
        var n = await Nuevo();
        var turno = n.Turno();
        await _repositorio.AbrirTurno(turno);
        var corte = new CorteDeCaja(n.Dueno, Hoy.AddHours(8), 342m, 329.50m);

        Assert.True(await _repositorio.Cortar(n.Id, turno.Id, corte));
        Assert.True(await _repositorio.Cortar(n.Id, turno.Id, corte with { Contado = 342m }));

        Assert.Equal(turno with { Serie = "C1", Corte = corte }, await _repositorio.Turno(n.Id, turno.Id));
        Assert.Null(await _repositorio.AbrirTurno(turno)); // la apertura que se repite tarde no lo abre de nuevo
        Assert.NotNull((await _repositorio.Turno(n.Id, turno.Id))!.Corte);
        Assert.Null(await _repositorio.AbrirTurno(n.Turno()));
        Assert.False(await _repositorio.Cortar(n.Id, Guid.NewGuid(), corte));
    }

    [Fact]
    public async Task Un_Anticipo_queda_en_su_Encargo_y_repetirlo_no_cambia_nada()
    {
        var n = await Nuevo();
        var (encargo, turno) = await Listo(n, 3240m);
        var foto = new Foto(n.Id, Guid.NewGuid(), "image/png", [1]);
        await _repositorio.GuardarFoto(foto);
        var anticipo = n.Anticipo(encargo, turno, 1, 1470m) with
        {
            Metodo = MetodoDePago.Transferencia,
            Referencia = "A-77",
            FotoId = foto.Id,
        };

        foreach (var respuesta in await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
                     () => _repositorio.CrearAnticipo(anticipo, soloSiCabe: true)))))
            Assert.Null(respuesta);
        Assert.Null(await _repositorio.CrearAnticipo(anticipo with { Monto = 9999m }, soloSiCabe: true));

        var leido = Assert.Single(await _repositorio.Encargos(n.Id));
        // El total y lo dejado son los que el servidor ve al recibirlo, no los que traía la Caja.
        Assert.Equal(anticipo with { Usuario = "Ana", Total = 3240m, Dejado = 1470m }, Assert.Single(leido.Anticipos));
        Assert.Null(await _repositorio.CrearAnticipo(n.Anticipo(encargo, turno, 2, 70m), soloSiCabe: true));
        leido = Assert.Single(await _repositorio.Encargos(n.Id));
        Assert.Equal((3240m, 1540m), leido.Anticipos.Where(a => a.Monto == 70m).Select(a => (a.Total, a.Dejado)).Single());
        Assert.Equal((3240m, 1700m, 0m), (leido.PorEntregar, leido.Falta, leido.Sobra));
    }

    [Fact]
    public async Task Dos_a_la_vez_no_pasan_de_lo_que_falta()
    {
        var n = await Nuevo();
        var (encargo, turno) = await Listo(n, 500m);

        var respuestas = await Task.WhenAll(Enumerable.Range(1, 8).Select(i => Task.Run(
            () => _repositorio.CrearAnticipo(n.Anticipo(encargo, turno, i, 200m), soloSiCabe: true))));

        Assert.Equal(2, respuestas.Count(r => r is null));
        Assert.Equal(6, respuestas.Count(r => r == "anticipo_de_mas"));
        Assert.Equal(100m, Assert.Single(await _repositorio.Encargos(n.Id)).Falta);
    }

    [Fact]
    public async Task Lo_que_ya_se_recibio_se_guarda_aunque_pase_de_lo_que_falta()
    {
        var n = await Nuevo();
        var (encargo, turno) = await Listo(n, 500m);

        await Task.WhenAll(Enumerable.Range(1, 2).Select(i => Task.Run(
            () => _repositorio.CrearAnticipo(n.Anticipo(encargo, turno, i, 300m), soloSiCabe: false))));

        var leido = Assert.Single(await _repositorio.Encargos(n.Id));
        Assert.Equal((2, 0m, 100m), (leido.Anticipos.Count, leido.Falta, leido.Sobra));
    }

    [Fact]
    public async Task Un_numero_no_se_repite_en_el_Negocio_ni_guarda_el_segundo()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        var (encargo, turno) = await Listo(n, 500m);
        var (ajeno, suTurno) = await Listo(otro, 500m);

        var respuestas = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Task.Run(
            () => _repositorio.CrearAnticipo(n.Anticipo(encargo, turno, 1, 10m), soloSiCabe: false))));

        Assert.Equal(5, respuestas.Count(r => r == "numero_repetido"));
        Assert.Single(Assert.Single(await _repositorio.Encargos(n.Id)).Anticipos);
        Assert.Null(await _repositorio.CrearAnticipo(otro.Anticipo(ajeno, suTurno, 1, 10m), soloSiCabe: false));
        Assert.Equal("encargo_desconocido",
            await _repositorio.CrearAnticipo(n.Anticipo(ajeno, turno, 2, 10m), soloSiCabe: false));
    }

    [Fact]
    public async Task El_Comprobante_empieza_sin_pedirse_y_es_de_cada_Negocio()
    {
        var (n, otro) = (await Nuevo(), await Nuevo());
        Assert.Empty(await _repositorio.MetodosConComprobante(n.Id));

        await _repositorio.PedirComprobante(n.Id, MetodoDePago.Transferencia, true);
        await _repositorio.PedirComprobante(n.Id, MetodoDePago.Transferencia, true);
        await _repositorio.PedirComprobante(n.Id, MetodoDePago.Tarjeta, true);
        await _repositorio.PedirComprobante(n.Id, MetodoDePago.Tarjeta, false);

        Assert.Equal([MetodoDePago.Transferencia], await _repositorio.MetodosConComprobante(n.Id));
        Assert.Empty(await _repositorio.MetodosConComprobante(otro.Id));
    }

    [Fact]
    public void Cumple_los_ejemplos_de_lo_que_falta()
    {
        decimal D(JsonNode? n) => decimal.Parse(n!.GetValue<string>(), CultureInfo.InvariantCulture);
        var ejemplos = JsonNode.Parse(File.ReadAllText(RutaDeEjemplos()))!;
        foreach (var e in ejemplos["cuentas"]!.AsArray())
        {
            var encargo = new Encargo(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), null, Guid.NewGuid(), Hoy,
                [.. e!["lineas"]!.AsArray().Select(l => new LineaDeEncargo(Guid.NewGuid(), null, "x", D(l![0]), D(l[1]),
                    null, null, null, Enum.Parse<EstadoDeLinea>(l[2]!.GetValue<string>(), ignoreCase: true)))])
            {
                Anticipos = [.. e["anticipos"]!.AsArray().Select(a => new Anticipo(Guid.NewGuid(), Guid.NewGuid(),
                    Guid.NewGuid(), Guid.NewGuid(), "C1-0001", D(a), MetodoDePago.Efectivo, null, null, Guid.NewGuid(),
                    Hoy, 0m, 0m))],
                Ventas = [.. (e["usados"]?.AsArray() ?? []).Select(u => Entrega() with { AnticipoUsado = D(u) })],
                Devueltos = [.. (e["devueltos"]?.AsArray() ?? []).Select(d => new AnticipoDevuelto(Guid.NewGuid(),
                    Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), D(d), MetodoDePago.Efectivo, Guid.NewGuid(), Hoy))],
                Cancelacion = e["quedarse"] is { } quedarse
                    ? new(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), MotivoDeCancelar.YaNoLoQuiere,
                        DestinoDelAnticipo.Quedarse, D(quedarse), Guid.NewGuid(), Hoy)
                    : null,
            };
            var caso = e["caso"]!.GetValue<string>();
            Assert.Equal((caso, D(e["porEntregar"]), D(e["falta"]), D(e["sobra"]), D(e["quedado"] ?? "0")),
                (caso, encargo.PorEntregar, encargo.Falta, encargo.Sobra, encargo.Quedado));
        }
        foreach (var e in ejemplos["entregas"]!.AsArray())
        {
            var encargo = new Encargo(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), null, Guid.NewGuid(), Hoy, [])
            {
                Ventas = [Entrega() with { AnticipoUsado = -D(e!["dejado"]) }],
            };
            Assert.Equal(D(e["anticipo"]), encargo.AnticipoPara(D(e["total"])));
            Assert.Equal(D(e["cobrar"]), D(e["total"]) - encargo.AnticipoPara(D(e["total"])));
        }

        static Venta Entrega() => new(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), "C1-0001",
            Guid.NewGuid(), Hoy, [], []);
    }

    private static string RutaDeEjemplos([System.Runtime.CompilerServices.CallerFilePath] string aqui = "") =>
        Path.Combine(Path.GetDirectoryName(aqui)!, "../../../ejemplos/anticipos.json");

    private record DatosDeNegocio(Guid Id, Guid Dueno, Guid Cliente, Caja Caja)
    {
        public Turno Turno() => new(Id, Guid.NewGuid(), Caja.Id, Dueno, Hoy, 200.50m);

        public Anticipo Anticipo(Encargo encargo, Turno turno, int numero, decimal monto) => new(
            Id, Guid.NewGuid(), encargo.Id, turno.Id, $"C1-{numero:D4}", monto, MetodoDePago.Efectivo, null, null, Dueno,
            Hoy.AddMinutes(numero), 3240m, monto);
    }

    private async Task<(Encargo, Turno)> Listo(DatosDeNegocio n, decimal precio)
    {
        var encargo = new Encargo(n.Id, Guid.NewGuid(), n.Cliente, null, n.Dueno, Hoy,
            [new(Guid.NewGuid(), null, "Silla", 1m, precio, null, null, null, EstadoDeLinea.Pendiente)]);
        await _repositorio.CrearEncargo(encargo, false);
        var turno = n.Turno();
        await _repositorio.AbrirTurno(turno);
        return (encargo, turno);
    }

    private async Task<DatosDeNegocio> Nuevo()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        await _repositorio.CrearNegocio(negocio, [dueno]);
        var cliente = new Cliente(negocio.Id, Guid.NewGuid(), "Zoila", "5555-9999");
        await _repositorio.CrearCliente(cliente, false);
        return new(negocio.Id, dueno.Id, cliente.Id, await _repositorio.RegistrarCaja(negocio.Id, Guid.NewGuid()));
    }
}

public class AnticiposEnMemoria(EnMemoria almacen) : AnticiposPruebas(almacen), IClassFixture<EnMemoria>;

public class AnticiposEnPostgres(EnPostgres almacen) : AnticiposPruebas(almacen), IClassFixture<EnPostgres>;
