using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

/// <summary>Cancelar un Encargo por la API: quién puede, qué pasa con el Anticipo y el Saldo a favor.</summary>
public abstract class CancelacionesPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record Resultado(EncargoLeido Encargo, ClienteLeido Cliente);
    private record ClienteLeido(Guid Id, string Saldo, bool PuedeFiar);
    private record EncargoLeido(Guid Id, LineaLeida[] Lineas, AnticipoLeido[] Anticipos, VentaLeida[] Ventas, DevueltoLeido[] Devueltos,
        CancelacionLeida? Cancelacion);
    private record LineaLeida(Guid Id, string Estado, string? Costo, bool EnExistencias);
    private record AnticipoLeido(string Numero, string Monto, string Metodo);
    private record VentaLeida(Guid Id);
    private record DevueltoLeido(Guid Id, string Monto, string Metodo);
    private record CancelacionLeida(Guid Id, string Motivo, string? Destino, string Monto, string Quedado, string Usuario);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record Existencia(Guid ProductoId, string Cantidad);

    [Fact]
    public async Task No_se_consiguio_devuelve_todo_el_Anticipo_y_no_acepta_otra_cosa()
    {
        var t = await Nuevo();
        await t.Anticipo("1470");

        foreach (var (destino, devueltos) in new[]
                 {
                     ("quedarse", Devueltos()), ("aFavor", Devueltos(("1470", "saldoAFavor"))), ("devolver", Devueltos(("1000", "efectivo"))),
                 })
            Assert.Equal("datos_invalidos", await t.Rechazada(t.Cancelar("noSeConsiguio", destino, "1470", devueltos)));
        var (encargo, cliente) = await t.Cancelada(t.Cancelar("noSeConsiguio", "devolver", "1470", Devueltos(("1470", "efectivo"))));

        Assert.Equal("cancelado", Assert.Single(encargo.Lineas).Estado);
        Assert.Equal([(1470m, "efectivo")], encargo.Devueltos.Select(d => (D(d.Monto), d.Metodo)));
        Assert.Equal(("noSeConsiguio", "devolver", 1470m, 0m, "Ana"), (encargo.Cancelacion!.Motivo, encargo.Cancelacion.Destino,
            D(encargo.Cancelacion.Monto), D(encargo.Cancelacion.Quedado), encargo.Cancelacion.Usuario));
        Assert.Equal(0m, D(cliente.Saldo));
    }

    [Fact]
    public async Task Ya_no_lo_quiere_permite_quedarse_el_Anticipo_sin_que_sea_Venta()
    {
        var t = await Nuevo();
        await t.Anticipo("100");

        var (encargo, cliente) = await t.Cancelada(t.Cancelar("yaNoLoQuiere", "quedarse", "100", Devueltos()));

        Assert.Equal(100m, D(encargo.Cancelacion!.Quedado));
        Assert.Empty(encargo.Ventas);
        Assert.Empty(encargo.Devueltos);
        Assert.Equal(0m, D(cliente.Saldo));
    }

    [Fact]
    public async Task Con_dinero_en_el_Encargo_solo_cancela_el_Dueno_tambien_por_la_cola()
    {
        var t = await Nuevo();
        await t.Anticipo("100");
        var datos = t.Cancelar("yaNoLoQuiere", "quedarse", "100", Devueltos());

        var respuesta = await t.Cajero.PutAsJsonAsync($"cancelaciones/{Guid.NewGuid()}", datos);

        Assert.Equal(HttpStatusCode.Forbidden, respuesta.StatusCode);
        Assert.Equal("cancelar_pide_dueno", await Servidor.Codigo(respuesta));
        Assert.Equal("cancelar_pide_dueno", await Cola(t.Cajero, Guid.NewGuid(), "cancelacion", datos));
        Assert.Null((await t.Leer(t.Encargo)).Cancelacion);
    }

    [Fact]
    public async Task Sin_Anticipo_cancela_el_Cajero_y_nunca_recibe_el_Costo()
    {
        var t = await Nuevo();
        var encargo = Assert.Single(await _servidor.Repositorio.Encargos(t.Id));
        // Se compra a 777.77 y llega con su Viaje.
        await _servidor.Repositorio.CambiarLista(t.Id, Guid.NewGuid(),
            new(Cosa.DeEncargo(t.Encargo, t.Linea), encargo.AnotadoEn) { Marca = new(EstadoEnLista.Comprado, null, null, 777.77m) }, false);
        var viaje = await _servidor.Repositorio.PorLlegar(t.Id);
        await _servidor.Repositorio.CerrarViaje(t.Id, viaje.ViajeId!.Value, viaje.Huella, new(2026, 12, 30), encargo.AnotadoPor);

        var respuesta = await t.Cajero.PutAsJsonAsync($"cancelaciones/{Guid.NewGuid()}", t.Cancelar("yaNoLoQuiere", null, "0", Devueltos()));

        var texto = await respuesta.Content.ReadAsStringAsync();
        Assert.True(respuesta.IsSuccessStatusCode, texto);
        Assert.DoesNotContain("777", texto + await t.Cajero.GetStringAsync("encargos"));
        var linea = Assert.Single((await t.Leer(t.Encargo)).Lineas);
        Assert.Equal(("cancelado", true, 777.77m), (linea.Estado, linea.EnExistencias, D(linea.Costo!)));
        Assert.Equal(1m, D(Assert.Single(await Servidor.Leer<Existencia[]>(await t.Dueno.GetAsync("existencias"))).Cantidad));
    }

    [Fact]
    public async Task Repetirla_no_devuelve_dos_veces_aunque_ya_se_cortara_el_Turno()
    {
        var t = await Nuevo();
        await t.Anticipo("100");
        var (id, datos) = (Guid.NewGuid(), t.Cancelar("yaNoLoQuiere", "devolver", "100", Devueltos(("100", "efectivo"))));

        await t.Cancelada(datos, id);
        Assert.Null(await Cola(t.Dueno, id, "cancelacion", datos));
        await t.Cortar();
        await t.Cancelada(datos, id);
        Assert.Null(await Cola(t.Dueno, id, "cancelacion", datos));

        Assert.Single((await t.Leer(t.Encargo)).Devueltos);
        Assert.Equal("encargo_cerrado", await t.Rechazada(t.Cancelar("yaNoLoQuiere", null, "0", Devueltos())));
    }

    [Fact]
    public async Task Rechaza_lo_que_no_cuadra_y_no_guarda_nada()
    {
        var t = await Nuevo();
        await t.Anticipo("100");
        JsonObject Bien() => t.Cancelar("yaNoLoQuiere", "devolver", "100", Devueltos(("100", "efectivo")));

        foreach (var (datos, codigo) in new[]
                 {
                     (Con(Bien(), "destino", null), "datos_invalidos"),
                     (Con(Bien(), "monto", "0"), "datos_invalidos"),
                     (Con(Bien(), "monto", "100.001"), "datos_invalidos"),
                     (Con(Bien(), "turnoId", null), "datos_invalidos"),
                     (Con(Bien(), "lineas", new JsonArray()), "datos_invalidos"),
                     (Con(Bien(), "fecha", "2999-01-01"), "fecha_futura"),
                     (Con(Bien(), "turnoId", Guid.NewGuid()), "turno_desconocido"),
                     (Con(Bien(), "encargoId", Guid.NewGuid()), "encargo_desconocido"),
                     (Con(Bien(), "lineas", new JsonArray(Guid.NewGuid())), "encargo_cambio"),
                     (Con(Bien(), "devueltos", Devueltos(("60", "efectivo"), ("40", "efectivo"))), "datos_invalidos"),
                     (Con(Bien(), "devueltos", Devueltos(("100", "tarjeta"))), "devolucion_de_mas"),
                     (Con(Bien(), "destino", "aFavor"), "datos_invalidos"),
                 })
            Assert.Equal((datos.ToJsonString(), codigo), (datos.ToJsonString(), await t.Rechazada(datos)));

        await t.Cortar();
        Assert.Equal("turno_cerrado", await t.Rechazada(Bien()));
        Assert.Null((await t.Leer(t.Encargo)).Cancelacion);
    }

    [Fact]
    public async Task El_Saldo_a_favor_se_usa_en_otro_Encargo_y_no_cuenta_como_dinero()
    {
        var t = await Nuevo();
        await t.Anticipo("150");
        var (_, cliente) = await t.Cancelada(t.Cancelar("yaNoLoQuiere", "aFavor", "150", Devueltos(("150", "saldoAFavor"))));
        Assert.Equal((-150m, false), (D(cliente.Saldo), cliente.PuedeFiar));
        var otro = await t.Anotar("400");

        Assert.Equal("saldo_a_favor_no_alcanza", await Servidor.Codigo(await t.Cajero.PutAsJsonAsync(
            $"anticipos/{Guid.NewGuid()}", t.DatosDeAnticipo("150.01", "saldoAFavor", otro))));
        var (id, datos) = (Guid.NewGuid(), t.DatosDeAnticipo("100", "saldoAFavor", otro));
        await Bien(await t.Cajero.PutAsJsonAsync($"anticipos/{id}", datos));
        Assert.Null(await Cola(t.Cajero, id, "anticipo_con_saldo_a_favor", datos));
        // Ni por la cola se usa más de lo que hay, y por ahí no entra dinero.
        t.PasarNumero();
        Assert.Equal("saldo_a_favor_no_alcanza", await Cola(t.Cajero, Guid.NewGuid(), "anticipo_con_saldo_a_favor",
            t.DatosDeAnticipo("50.01", "saldoAFavor", otro)));
        Assert.Equal("datos_invalidos", await Cola(t.Cajero, Guid.NewGuid(), "anticipo_con_saldo_a_favor",
            t.DatosDeAnticipo("10", "efectivo", otro)));

        Assert.Equal(-50m, D((await t.ElCliente()).Saldo));
        Assert.Equal([("saldoAFavor", 100m)], (await t.Leer(otro)).Anticipos.Select(a => (a.Metodo, D(a.Monto))));
        Assert.Equal("datos_invalidos", await Servidor.Codigo(
            await t.Dueno.PutAsJsonAsync("metodos-de-pago/saldoAFavor", new { pideComprobante = true })));
        Assert.Equal("datos_invalidos", await Servidor.Codigo(await t.Dueno.PutAsJsonAsync($"anticipos-devueltos/{Guid.NewGuid()}",
            new { encargoId = otro, turnoId = t.Turno, monto = "1", metodo = "saldoAFavor", devueltoEn = Ayer })));
    }

    [Fact]
    public async Task Una_entrega_y_un_Anticipo_sin_conexion_que_llegan_despues_no_se_pierden()
    {
        var t = await Nuevo();
        await Bien(await t.Cajero.PutAsync($"encargos/{t.Encargo}/lineas/{t.Linea}/llego", null));
        await t.Cancelada(t.Cancelar("yaNoLoQuiere", null, "0", Devueltos()));
        Assert.Equal(1m, (await _servidor.Repositorio.Existencias(t.Id)).Single().Cantidad);

        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "anticipo", t.DatosDeAnticipo("200", "efectivo", t.Encargo)));
        t.PasarNumero();
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta", new JsonObject
        {
            ["encargoId"] = t.Encargo,
            ["turnoId"] = t.Turno,
            ["numero"] = "C1-0002",
            ["vendidaEn"] = Ayer,
            ["lineas"] = new JsonArray(new JsonObject { ["id"] = t.Linea, ["precio"] = "3240" }),
            ["pagos"] = new JsonArray(new JsonObject { ["forma"] = "efectivo", ["monto"] = "3240" }),
        }));

        var encargo = await t.Leer(t.Encargo);
        Assert.Equal(("entregado", true), (encargo.Lineas[0].Estado, encargo.Lineas[0].EnExistencias));
        Assert.Equal((1, 1), (encargo.Ventas.Length, encargo.Anticipos.Length));
        Assert.NotNull(encargo.Cancelacion);
        Assert.Equal(0m, (await _servidor.Repositorio.Existencias(t.Id)).Single().Cantidad);
        Assert.Equal(200m, (await _servidor.Repositorio.Encargos(t.Id)).Single().Sobra);
    }

    [Fact]
    public async Task Cada_Negocio_cancela_lo_suyo_y_cancelado_ya_deja_apagar_la_Funcion()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());
        var datos = t.Cancelar("yaNoLoQuiere", null, "0", Devueltos());
        Assert.Equal("encargo_desconocido", await otro.Rechazada(datos));
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await otro.Dueno.PutAsJsonAsync($"/negocios/{t.Id}/cancelaciones/{Guid.NewGuid()}", datos)).StatusCode);
        Task<HttpResponseMessage> Apagar() => t.Dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = false });
        Assert.False((await Apagar()).IsSuccessStatusCode);

        await t.Cancelada(datos);

        await Bien(await Apagar());
        Assert.Equal("funcion_apagada", await t.Rechazada(datos));
    }

    public void Dispose() => _servidor.Dispose();

    private const string Ayer = "2026-12-31T12:00:00-06:00";

    private static JsonArray Devueltos(params (string Monto, string Metodo)[] devueltos) =>
        [.. devueltos.Select(d => new JsonObject { ["id"] = Guid.NewGuid(), ["monto"] = d.Monto, ["metodo"] = d.Metodo })];

    private static JsonObject Con(JsonObject datos, string campo, JsonNode? valor)
    {
        datos[campo] = valor;
        return datos;
    }

    /// <summary>La Caja 1 con su Turno y un Encargo de Q3,240 sin comprar.</summary>
    private class Tienda(Guid id, HttpClient dueno, HttpClient cajero)
    {
        private int _numero;
        private readonly Guid _cliente = Guid.NewGuid();
        public Guid Id => id;
        public HttpClient Dueno => dueno;
        public HttpClient Cajero => cajero;
        public Guid Encargo { get; private set; }
        public Guid Linea { get; private set; }
        public Guid Turno { get; } = Guid.NewGuid();

        public async Task Preparar()
        {
            await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true }));
            await Bien(await cajero.PutAsJsonAsync($"clientes/{_cliente}", new { nombre = "Marta", telefono = "5555-0101" }));
            Encargo = await Anotar("3240");
            Linea = (await Leer(Encargo)).Lineas[0].Id;
            var caja = Guid.NewGuid();
            await Bien(await dueno.PutAsync($"cajas/{caja}", null));
            Assert.Null(await Cola(cajero, Turno, "turno",
                new JsonObject { ["cajaId"] = caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "0" }));
        }

        public async Task<Guid> Anotar(string precio)
        {
            var encargo = Guid.NewGuid();
            await Bien(await dueno.PutAsJsonAsync($"encargos/{encargo}", new
            {
                clienteId = _cliente,
                anotadoEn = Ayer,
                lineas = new[] { new { id = Guid.NewGuid(), descripcion = "Refri", cantidad = "1", precio, costoEstimado = "777.10" } },
            }));
            return encargo;
        }

        public void PasarNumero() => _numero++;

        public JsonObject DatosDeAnticipo(string monto, string metodo, Guid encargo) => new()
        {
            ["encargoId"] = encargo,
            ["turnoId"] = Turno,
            ["numero"] = $"C1-{_numero + 1:D4}",
            ["monto"] = monto,
            ["metodo"] = metodo,
            ["recibidoEn"] = Ayer,
            ["total"] = "0",
            ["dejado"] = "0",
        };

        public async Task Anticipo(string monto)
        {
            await Bien(await cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", DatosDeAnticipo(monto, "efectivo", Encargo)));
            _numero++;
        }

        public JsonObject Cancelar(string motivo, string? destino, string monto, JsonArray devueltos) => new()
        {
            ["encargoId"] = Encargo,
            ["turnoId"] = Turno,
            ["motivo"] = motivo,
            ["destino"] = destino,
            ["monto"] = monto,
            ["lineas"] = new JsonArray(Linea),
            ["devueltos"] = devueltos,
            ["canceladoEn"] = Ayer,
            ["fecha"] = "2026-12-31",
        };

        public async Task<Resultado> Cancelada(JsonObject datos, Guid? cancelacion = null) => await Servidor.Leer<Resultado>(
            await dueno.PutAsJsonAsync($"cancelaciones/{cancelacion ?? Guid.NewGuid()}", datos));

        public async Task<string> Rechazada(JsonObject datos) =>
            await Servidor.Codigo(await dueno.PutAsJsonAsync($"cancelaciones/{Guid.NewGuid()}", datos));

        public async Task Cortar() => Assert.Null(await Cola(cajero, Guid.NewGuid(), "corte", new JsonObject
        {
            ["turnoId"] = Turno,
            ["cortadoEn"] = Ayer,
            ["esperado"] = "0",
            ["contado"] = "0",
        }));

        public async Task<EncargoLeido> Leer(Guid encargo) =>
            (await Servidor.Leer<EncargoLeido[]>(await dueno.GetAsync("encargos"))).Single(e => e.Id == encargo);

        public async Task<ClienteLeido> ElCliente() =>
            (await Servidor.Leer<ClienteLeido[]>(await cajero.GetAsync("clientes"))).Single(c => c.Id == _cliente);
    }

    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        var t = new Tienda(id, dueno, cajero);
        await t.Preparar();
        return t;
    }

    private static decimal D(string texto) => decimal.Parse(texto, CultureInfo.InvariantCulture);

    private static async Task<string?> Cola(HttpClient usuario, Guid id, string tipo, JsonObject datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo, datos } }))).Rechazo;

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class CancelacionesEnMemoria(EnMemoria almacen) : CancelacionesPruebas(almacen), IClassFixture<EnMemoria>;

public class CancelacionesEnPostgres(EnPostgres almacen) : CancelacionesPruebas(almacen), IClassFixture<EnPostgres>;
