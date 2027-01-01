using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

public abstract class AnticiposPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record CajaLeida(Guid Id, string Nombre, string Serie);
    private record EncargoLeido(Guid Id, AnticipoLeido[] Anticipos);
    private record AnticipoLeido(
        Guid Id, string Numero, string Monto, string Metodo, string? Referencia, Guid? FotoId, string Usuario,
        DateTime RecibidoEn, string Total, string Dejado);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record Configuracion(string[] Funciones, string[] ConComprobante);

    [Fact]
    public async Task Solo_el_Dueno_registra_Cajas_y_cada_una_tiene_su_serie()
    {
        var t = await Nuevo();
        var id = Guid.NewGuid();

        var delCajero = await t.Cajero.PutAsync($"cajas/{id}", null);
        var dos = await Servidor.Leer<CajaLeida>(await t.Dueno.PutAsync($"cajas/{id}", null));
        var repetida = await Servidor.Leer<CajaLeida>(await t.Dueno.PutAsync($"cajas/{id}", null));

        Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (delCajero.StatusCode, await Servidor.Codigo(delCajero)));
        Assert.Equal(new(id, "Caja 2", "C2"), dos);
        Assert.Equal(dos, repetida);
    }

    [Fact]
    public async Task El_Cajero_recibe_un_Anticipo_con_Comprobante_y_los_dos_lo_ven_sin_costos()
    {
        var t = await Nuevo();
        var foto = Guid.NewGuid();
        await Bien(await t.Cajero.PutAsync($"fotos/{foto}", new ByteArrayContent([0xFF, 0xD8, 0xFF, 1])
        {
            Headers = { ContentType = new MediaTypeHeaderValue("application/octet-stream") },
        }));
        var (id, datos) = (Guid.NewGuid(), t.Anticipo(1, "1470", "transferencia"));
        (datos["referencia"], datos["fotoId"]) = (" A-77 ", foto);

        var respuesta = await t.Cajero.PutAsJsonAsync($"anticipos/{id}", datos);

        Assert.DoesNotContain("777.77", await respuesta.Content.ReadAsStringAsync());
        Assert.Equal(id, Assert.Single((await Servidor.Leer<EncargoLeido>(respuesta)).Anticipos).Id);
        foreach (var usuario in new[] { t.Dueno, t.Cajero })
        {
            var leido = Assert.Single(await t.Anticipos(usuario));
            Assert.Equal((id, "C1-0001", 1470m, "transferencia", "A-77", foto, "Luis"),
                (leido.Id, leido.Numero, Monto(leido.Monto), leido.Metodo, leido.Referencia, leido.FotoId, leido.Usuario));
            Assert.Equal((3240m, 1470m), (Monto(leido.Total), Monto(leido.Dejado)));
            Assert.Equal(new DateTime(2026, 12, 31, 18, 0, 0, DateTimeKind.Utc), leido.RecibidoEn.ToUniversalTime());
        }
        Assert.DoesNotContain("777.77", await t.Cajero.GetStringAsync("encargos"));
    }

    [Fact]
    public async Task Con_conexion_no_pasa_de_lo_que_falta()
    {
        var t = await Nuevo();
        await Bien(await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", t.Anticipo(1, "3000")));

        var deMas = await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", t.Anticipo(2, "240.01"));
        // Ese número no quedó usado: la Caja lo vuelve a dar.
        var justo = await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", t.Anticipo(2, "240"));

        Assert.Equal("anticipo_de_mas", await Servidor.Codigo(deMas));
        await Bien(justo);
        Assert.Equal(["C1-0001", "C1-0002"], (await t.Anticipos(t.Dueno)).Select(a => a.Numero));
    }

    [Fact]
    public async Task Lo_recibido_sin_conexion_se_guarda_aunque_bajara_el_precio_o_pase_de_lo_que_falta()
    {
        var t = await Nuevo();
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Linea}/precio", new { precio = "1000" }));
        var (id, datos) = (Guid.NewGuid(), t.Anticipo(1, "3240"));

        foreach (var _ in new int[3]) Assert.Null(await Cola(t.Cajero, id, "anticipo", datos));

        Assert.Equal(3240m, Monto(Assert.Single(await t.Anticipos(t.Dueno)).Monto));
    }

    [Fact]
    public async Task Turno_Anticipo_y_Corte_suben_en_orden_y_repetirlos_no_cambia_nada()
    {
        var t = await Nuevo();
        var (turno, corte) = (Guid.NewGuid(), Guid.NewGuid());
        await Bien(await t.Dueno.PutAsync($"cajas/{t.OtraCaja}", null));
        var abrir = new JsonObject { ["cajaId"] = t.OtraCaja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "200.50" };
        var anticipo = t.Anticipo(1, "100", turno: turno, serie: "C2");
        var cortar = new JsonObject
        {
            ["turnoId"] = turno,
            ["cortadoEn"] = Ayer,
            ["esperado"] = "300.50",
            ["contado"] = "288",
        };

        foreach (var _ in new int[2])
        {
            Assert.Null(await Cola(t.Cajero, turno, "turno", abrir));
            Assert.Null(await Cola(t.Cajero, corte, "corte", cortar));
        }
        // Subió después del Corte: sigue en el Turno en que se recibió.
        var id = Guid.NewGuid();
        Assert.Null(await Cola(t.Cajero, id, "anticipo", anticipo));
        // Otro Corte del mismo Turno no lo edita.
        Assert.Equal("turno_cerrado",
            await Cola(t.Dueno, Guid.NewGuid(), "corte", Con(cortar, "contado", "300.50")));

        var leido = (await _servidor.Repositorio.Turno(t.Id, turno))!;
        Assert.Equal((200.50m, 300.50m, 288m), (leido.FondoInicial, leido.Corte!.Esperado, leido.Corte.Contado));
        var guardado = Assert.Single(Assert.Single(await _servidor.Repositorio.Encargos(t.Id)).Anticipos);
        Assert.Equal((id, turno, "C2-0001"), (guardado.Id, guardado.TurnoId, guardado.Numero));
    }

    [Fact]
    public async Task Pide_un_Turno_abierto_de_la_Caja_y_un_solo_Turno_a_la_vez()
    {
        var t = await Nuevo();
        var abrir = new JsonObject { ["cajaId"] = t.Caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "0" };
        var cortar = new JsonObject
        {
            ["turnoId"] = t.Turno,
            ["cortadoEn"] = Ayer,
            ["esperado"] = "0",
            ["contado"] = "0",
        };

        Assert.Equal("turno_abierto", await Cola(t.Cajero, Guid.NewGuid(), "turno", abrir));
        Assert.Equal("caja_desconocida",
            await Cola(t.Cajero, Guid.NewGuid(), "turno", Con(abrir, "cajaId", Guid.NewGuid())));
        Assert.Equal("turno_desconocido",
            await Cola(t.Cajero, Guid.NewGuid(), "anticipo", t.Anticipo(1, "1", turno: Guid.NewGuid())));
        Assert.Equal("turno_desconocido",
            await Cola(t.Cajero, Guid.NewGuid(), "corte", Con(cortar, "turnoId", Guid.NewGuid())));
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "corte", cortar));
        Assert.Equal("turno_cerrado",
            await Servidor.Codigo(await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", t.Anticipo(1, "1"))));
    }

    [Theory]
    [InlineData("numero", "C2-0001")] // de otra Caja
    [InlineData("numero", "C1-1")]
    [InlineData("numero", "C1-0000")]
    [InlineData("numero", "C1-00001")]
    [InlineData("monto", "0")]
    [InlineData("monto", "-5")]
    [InlineData("monto", "1.005")]
    [InlineData("metodo", "cheque")]
    [InlineData("referencia", "  ")]
    [InlineData("total", "1.005")]
    public async Task No_acepta_datos_invalidos(string campo, string valor)
    {
        var t = await Nuevo();

        Assert.Equal("datos_invalidos",
            await Cola(t.Cajero, Guid.NewGuid(), "anticipo", Con(t.Anticipo(1, "1"), campo, valor)));
        Assert.Empty(await t.Anticipos(t.Dueno));
    }

    [Fact]
    public async Task Dos_dispositivos_con_el_mismo_numero_no_quedan_los_dos()
    {
        var t = await Nuevo();

        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "anticipo", t.Anticipo(1, "100")));
        Assert.Equal("numero_repetido", await Cola(t.Dueno, Guid.NewGuid(), "anticipo", t.Anticipo(1, "50")));
        Assert.Equal("encargo_desconocido", await Cola(t.Dueno, Guid.NewGuid(), "anticipo",
            Con(t.Anticipo(2, "50"), "encargoId", Guid.NewGuid())));
        Assert.Equal("foto_desconocida", await Cola(t.Dueno, Guid.NewGuid(), "anticipo",
            Con(t.Anticipo(2, "50"), "fotoId", Guid.NewGuid())));
        Assert.Single(await t.Anticipos(t.Dueno));
    }

    [Fact]
    public async Task El_Dueno_pide_Comprobante_por_metodo_y_baja_a_todos()
    {
        var t = await Nuevo();
        Assert.Empty((await Servidor.Leer<Configuracion>(await t.Cajero.GetAsync("configuracion"))).ConComprobante);

        var delCajero = await t.Cajero.PutAsJsonAsync("metodos-de-pago/transferencia", new { pideComprobante = true });
        await Bien(await t.Dueno.PutAsJsonAsync("metodos-de-pago/transferencia", new { pideComprobante = true }));
        var enEfectivo = await t.Dueno.PutAsJsonAsync("metodos-de-pago/efectivo", new { pideComprobante = true });

        Assert.Equal("solo_dueno", await Servidor.Codigo(delCajero));
        Assert.Equal("datos_invalidos", await Servidor.Codigo(enEfectivo));
        Assert.Equal(["transferencia"],
            (await Servidor.Leer<Configuracion>(await t.Cajero.GetAsync("configuracion"))).ConComprobante);
        var sin = t.Anticipo(1, "10", "transferencia");
        Assert.Equal("falta_comprobante",
            await Servidor.Codigo(await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", sin)));
        await Bien(await t.Cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", Con(sin, "referencia", "123")));
        // Ya recibido cuando el Dueño lo empezó a pedir.
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "anticipo", t.Anticipo(2, "10", "transferencia")));
    }

    [Fact]
    public async Task Cada_Negocio_solo_toca_lo_suyo()
    {
        var (t, otro) = (await Nuevo(), await Nuevo());

        Assert.Equal("turno_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "anticipo", t.Anticipo(1, "1")));
        Assert.Equal("encargo_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "anticipo",
            Con(otro.Anticipo(1, "1"), "encargoId", t.Encargo)));
        Assert.Equal("caja_desconocida", await Cola(otro.Dueno, Guid.NewGuid(), "turno",
            new JsonObject { ["cajaId"] = t.Caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "0" }));
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await otro.Dueno.PutAsync($"/negocios/{t.Id}/cajas/{Guid.NewGuid()}", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await otro.Dueno.PutAsJsonAsync(
            $"/negocios/{t.Id}/anticipos/{Guid.NewGuid()}", t.Anticipo(1, "1"))).StatusCode);
        Assert.Empty(await t.Anticipos(t.Dueno));
    }

    public void Dispose() => _servidor.Dispose();

    private const string Ayer = "2026-12-31T12:00:00-06:00";

    private record Tienda(
        Guid Id, HttpClient Dueno, HttpClient Cajero, Guid Caja, Guid Turno, Guid Encargo, Guid Linea)
    {
        public Guid OtraCaja { get; } = Guid.NewGuid();

        public JsonObject Anticipo(
            int numero, string monto, string metodo = "efectivo", Guid? turno = null, string serie = "C1") => new()
            {
                ["encargoId"] = Encargo,
                ["turnoId"] = turno ?? Turno,
                ["numero"] = $"{serie}-{numero:D4}",
                ["monto"] = monto,
                ["metodo"] = metodo,
                ["recibidoEn"] = Ayer,
                ["total"] = "3240",
                ["dejado"] = "1470",
            };

        public async Task<AnticipoLeido[]> Anticipos(HttpClient usuario) =>
            Assert.Single(await Servidor.Leer<EncargoLeido[]>(await usuario.GetAsync("encargos"))).Anticipos;
    }

    /// <summary>Un Negocio con Encargos encendida, un Encargo de Q3,240 y la Caja 1 con su Turno abierto.</summary>
    private async Task<Tienda> Nuevo()
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true }));
        var t = new Tienda(
            id, dueno, cajero, Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var cliente = Guid.NewGuid();
        await Bien(await cajero.PutAsJsonAsync($"clientes/{cliente}", new { nombre = "Marta", telefono = "5555-0101" }));
        await Bien(await dueno.PutAsJsonAsync($"encargos/{t.Encargo}", new
        {
            clienteId = cliente,
            anotadoEn = Ayer,
            lineas = new[] { new { id = t.Linea, descripcion = "Refri", cantidad = "1", precio = "3240", costoEstimado = "777.77" } },
        }));
        await Bien(await dueno.PutAsync($"cajas/{t.Caja}", null));
        Assert.Null(await Cola(cajero, t.Turno, "turno",
            new JsonObject { ["cajaId"] = t.Caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "0" }));
        return t;
    }

    private static JsonObject Con(JsonObject datos, string campo, JsonNode valor)
    {
        var otro = datos.DeepClone().AsObject();
        otro[campo] = valor;
        return otro;
    }

    private static decimal Monto(string texto) => decimal.Parse(texto, System.Globalization.CultureInfo.InvariantCulture);

    private static async Task<string?> Cola(HttpClient usuario, Guid id, string tipo, JsonObject datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo, datos } }))).Rechazo;

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class AnticiposEnMemoria(EnMemoria almacen) : AnticiposPruebas(almacen), IClassFixture<EnMemoria>;

public class AnticiposEnPostgres(EnPostgres almacen) : AnticiposPruebas(almacen), IClassFixture<EnPostgres>;
