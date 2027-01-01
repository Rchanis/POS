using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Pos.Pruebas.Api;

/// <summary>Entregar y cobrar un Encargo: la Venta, el Anticipo que usa, lo que sobra y lo fiado.</summary>
public abstract class VentasPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen);

    private record Resultado(EncargoLeido Encargo, ClienteLeido Cliente);
    private record ClienteLeido(Guid Id, bool PuedeFiar, string? Limite, string Saldo);
    private record EncargoLeido(Guid Id, LineaLeida[] Lineas, VentaLeida[] Ventas, DevueltoLeido[] Devueltos);
    private record LineaLeida(Guid Id, string Estado, string Precio);
    private record VentaLeida(
        Guid Id, string Numero, string Usuario, VendidaLeida[] Lineas, PagoLeido[] Pagos, string Total,
        string AnticipoUsado, string? SaldoNuevo);
    private record VendidaLeida(Guid Id, string Descripcion, string Cantidad, string Precio, bool Repetida);
    private record PagoLeido(string Forma, string Monto, string? Recibido, string? Referencia);
    private record DevueltoLeido(Guid Id, string Monto, string Metodo, string Usuario);
    private record RespuestaDeCola(Guid Id, string? Rechazo);
    private record Existencia(Guid ProductoId, string Cantidad);

    [Fact]
    public async Task Un_Anticipo_de_1470_y_una_entrega_de_3240_cobran_1770_y_la_Venta_es_de_3240()
    {
        var t = await Nuevo("3240");
        await t.Anticipo("1470");

        var venta = t.Venta([0], Pago("anticipo", "1470"), Pago("efectivo", "1770", recibido: "1800"));
        var respuesta = await t.Cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", venta);

        Assert.DoesNotContain("777.77", await respuesta.Content.ReadAsStringAsync());
        Assert.DoesNotContain("osto", await t.Cajero.GetStringAsync("encargos").ContinueWith(
            c => c.Result.Replace("\"costoEstimado\":null", "").Replace("\"costo\":null", "")));
        foreach (var usuario in new[] { t.Dueno, t.Cajero })
        {
            var encargo = await t.Leer(usuario);
            var leida = Assert.Single(encargo.Ventas);
            Assert.Equal(("C1-0002", "Luis", 3240m, 1470m), (leida.Numero, leida.Usuario, D(leida.Total), D(leida.AnticipoUsado)));
            Assert.Equal([("anticipo", 1470m, null), ("efectivo", 1770m, (decimal?)1800m)],
                leida.Pagos.Select(p => (p.Forma, D(p.Monto), p.Recibido is null ? (decimal?)null : D(p.Recibido))));
            Assert.Equal("entregado", Assert.Single(encargo.Lineas).Estado);
        }
    }

    [Fact]
    public async Task Dos_entregas_usan_el_Anticipo_una_sola_vez_y_lo_demas_sigue_abierto()
    {
        var t = await Nuevo("1000", "600", "400");
        await t.Anticipo("1200");

        var primera = await t.Entregar([0], Pago("anticipo", "1000"));
        Assert.Equal(["entregado", "tienda", "tienda"], primera.Encargo.Lineas.Select(l => l.Estado));
        // Otra vez el Anticipo completo no: ya se usaron Q1,000.
        Assert.Equal("entrega_cambio", await t.Rechazada([1], Pago("anticipo", "600")));
        Assert.Equal("entrega_cambio", await t.Rechazada([1], Pago("efectivo", "600")));
        await t.Entregar([1], Pago("anticipo", "200"), Pago("tarjeta", "400"));
        var ultima = await t.Entregar([2], Pago("transferencia", "400"));

        Assert.All(ultima.Encargo.Lineas, l => Assert.Equal("entregado", l.Estado));
        Assert.Equal([1000m, 200m, 0m], ultima.Encargo.Ventas.Select(v => D(v.AnticipoUsado)));
    }

    [Fact]
    public async Task Un_Anticipo_en_un_Turno_y_la_entrega_en_otro_y_los_dos_Cortes_cuadran()
    {
        var t = await Nuevo("3240");
        await t.Anticipo("1470");
        Assert.Null(await t.Cortar("1470"));
        var segundo = await t.AbrirTurno("100");
        await t.Entregar([0], Pago("anticipo", "1470"), Pago("efectivo", "1770"));
        Assert.Null(await t.Cortar("1870"));

        // Lo que el servidor guardó de cada Turno suma lo que su Corte esperaba.
        var encargo = Assert.Single(await _servidor.Repositorio.Encargos(t.Id));
        Assert.Equal(1470m, encargo.Anticipos.Where(a => a.TurnoId == t.PrimerTurno).Sum(a => a.Monto));
        Assert.DoesNotContain(encargo.Ventas, v => v.TurnoId == t.PrimerTurno);
        var delSegundo = encargo.Ventas.Where(v => v.TurnoId == segundo).SelectMany(v => v.Pagos)
            .Where(p => p.Forma == FormaDePago.Efectivo).Sum(p => p.Monto);
        Assert.Equal(1770m, delSegundo);
        Assert.Equal(1470m, (await _servidor.Repositorio.Turno(t.Id, t.PrimerTurno))!.Corte!.Esperado);
        Assert.Equal(100m + delSegundo, (await _servidor.Repositorio.Turno(t.Id, segundo))!.Corte!.Esperado);
    }

    [Fact]
    public async Task Repetir_la_entrega_no_cobra_dos_veces()
    {
        var t = await Nuevo("500");
        await t.PonerFiado(true);
        var (id, venta) = (Guid.NewGuid(), t.Venta([0], Pago("efectivo", "100"), Pago("fiado", "400")));

        foreach (var _ in new int[2])
        {
            await Bien(await t.Cajero.PutAsJsonAsync($"ventas/{id}", venta));
            Assert.Null(await Cola(t.Cajero, id, "venta", venta));
        }

        Assert.Single((await t.Leer(t.Dueno)).Ventas);
        Assert.Equal(400m, D((await t.ElCliente()).Saldo));
    }

    [Fact]
    public async Task Con_conexion_solo_sale_lo_que_esta_en_la_tienda_y_al_precio_de_ahora()
    {
        var t = await Nuevo("500", "300");
        var sinLlegar = await t.OtraLinea();
        var ajena = (await Nuevo("1")).Lineas[0];

        Assert.Equal("no_ha_llegado", await t.Codigo(t.VentaDe([(sinLlegar, "80")], [Pago("efectivo", "80")], t.OtroEncargo)));
        Assert.Equal("linea_desconocida", await t.Codigo(t.VentaDe([(ajena, "1")], [Pago("efectivo", "1")])));
        Assert.Equal("linea_desconocida", await t.Codigo(t.VentaDe([(sinLlegar, "80")], [Pago("efectivo", "80")])));
        Assert.Equal("pago_no_cuadra", await t.Rechazada([0], Pago("efectivo", "499.99")));
        Assert.Equal("pago_no_cuadra", await t.Rechazada([0], Pago("efectivo", "500"), Pago("tarjeta", "0.01")));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Lineas[0]}/precio", new { precio = "550" }));
        Assert.Equal("entrega_cambio", await t.Rechazada([0], Pago("efectivo", "500")));
        Assert.Empty((await t.Leer(t.Dueno)).Ventas);
        await t.Entregar([1], Pago("efectivo", "300"));
        Assert.Equal("linea_cerrada", await t.Rechazada([1], Pago("efectivo", "300")));
        // El precio de lo entregado ya no cambia.
        Assert.Equal("linea_cerrada", await Servidor.Codigo(
            await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Lineas[1]}/precio", new { precio = "1" })));
    }

    [Fact]
    public async Task Lo_entregado_sin_conexion_guarda_el_precio_que_pago_el_Cliente()
    {
        var t = await Nuevo("500");
        var venta = t.Venta([0], Pago("efectivo", "500"));
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Lineas[0]}/precio", new { precio = "550" }));

        // Un precio que esa línea nunca tuvo no lo pudo ver ninguna Caja.
        Assert.Equal("precio_desconocido", await Cola(t.Cajero, Guid.NewGuid(), "venta",
            t.VentaDe([(t.Lineas[0], "1")], [Pago("efectivo", "1")])));
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta", venta));

        var leida = Assert.Single((await t.Leer(t.Dueno)).Ventas);
        Assert.Equal((500m, 500m), (D(leida.Total), D(Assert.Single(leida.Lineas).Precio)));
    }

    [Fact]
    public async Task Dos_Cajas_sin_conexion_que_entregan_lo_mismo_quedan_las_dos_y_se_ve_lo_cobrado_de_mas()
    {
        var t = await Nuevo("3240");
        await t.PonerFiado(true);
        await t.Anticipo("1470");
        var (dos, turno) = await t.OtraCaja();

        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta",
            t.Venta([0], Pago("anticipo", "1470"), Pago("efectivo", "1000"), Pago("fiado", "770"))));
        Assert.Null(await Cola(t.Dueno, dos, "venta", Con(Con(
            t.Venta([0], Pago("anticipo", "1470"), Pago("efectivo", "1000"), Pago("fiado", "770")),
            "turnoId", turno), "numero", "C2-0001")));

        var encargo = await t.Leer(t.Dueno);
        Assert.Equal([false, true], encargo.Ventas.Select(v => Assert.Single(v.Lineas).Repetida));
        // El Anticipo se usó una vez; lo que pagó la segunda vez es dinero suyo, y no debe dos veces lo fiado.
        Assert.Equal([1470m, -1000m], encargo.Ventas.Select(v => D(v.AnticipoUsado)));
        Assert.Equal(770m, D((await t.ElCliente()).Saldo));
        Assert.Equal(1000m, Assert.Single(await _servidor.Repositorio.Encargos(t.Id)).Sobra);
        // Se devuelve y queda en cero.
        await Bien(await t.Cajero.PutAsJsonAsync($"anticipos-devueltos/{Guid.NewGuid()}", t.Devolver("1000")));
        Assert.Equal(0m, Assert.Single(await _servidor.Repositorio.Encargos(t.Id)).Dejado);
    }

    [Fact]
    public async Task Dos_Cajas_sin_conexion_que_usan_el_mismo_Anticipo_dejan_a_la_vista_lo_que_falta_cobrar()
    {
        var t = await Nuevo("1000", "1000");
        await t.Anticipo("1000");
        var (dos, turno) = await t.OtraCaja();

        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta", t.Venta([0], Pago("anticipo", "1000"))));
        Assert.Null(await Cola(t.Dueno, dos, "venta",
            Con(Con(t.Venta([1], Pago("anticipo", "1000")), "turnoId", turno), "numero", "C2-0001")));

        var encargo = Assert.Single(await _servidor.Repositorio.Encargos(t.Id));
        Assert.Equal((-1000m, 1000m, 0m), (encargo.Dejado, encargo.Falta, encargo.Sobra));
        // Se cobra en un Turno como cualquier Anticipo y queda en cero.
        t.PasarNumero();
        await t.Anticipo("1000");
        Assert.Equal(0m, Assert.Single(await _servidor.Repositorio.Encargos(t.Id)).Falta);
    }

    [Fact]
    public async Task Lo_que_sobra_al_cerrar_se_devuelve_en_la_misma_entrega_o_despues()
    {
        var t = await Nuevo("500", "300");
        await t.Anticipo("700");
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Lineas[0]}/precio", new { precio = "350" }));
        JsonObject Con80(int[] lineas, string anticipo, string monto) => Con(
            t.VentaDe([.. lineas.Select(l => (t.Lineas[l], l == 0 ? "350" : "300"))], [Pago("anticipo", anticipo)]), "devuelto",
            new JsonObject { ["id"] = Guid.NewGuid(), ["monto"] = monto, ["metodo"] = "efectivo" });

        // Todavía queda algo abierto: no se devuelve. Ni un monto que no es.
        Assert.Equal("entrega_cambio", await t.Codigo(Con80([0], "350", "350")));
        Assert.Equal("entrega_cambio", await t.Codigo(Con80([0, 1], "650", "49")));
        var resultado = await Servidor.Leer<Resultado>(
            await t.Cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", Con80([0, 1], "650", "50")));

        var devuelto = Assert.Single(resultado.Encargo.Devueltos);
        Assert.Equal((50m, "efectivo", "Luis"), (D(devuelto.Monto), devuelto.Metodo, devuelto.Usuario));
        Assert.Equal("devolucion_de_mas", await Servidor.Codigo(
            await t.Cajero.PutAsJsonAsync($"anticipos-devueltos/{Guid.NewGuid()}", t.Devolver("0.01"))));
    }

    [Fact]
    public async Task Lo_devuelto_despues_no_se_repite()
    {
        var t = await Nuevo("500");
        await t.Anticipo("500");
        await Bien(await t.Dueno.PutAsJsonAsync($"encargos/{t.Encargo}/lineas/{t.Lineas[0]}/precio", new { precio = "420" }));
        await Bien(await t.Cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", t.VentaDe([(t.Lineas[0], "420")], [Pago("anticipo", "420")])));
        var id = Guid.NewGuid();

        Assert.Equal("devolucion_de_mas", await Servidor.Codigo(
            await t.Cajero.PutAsJsonAsync($"anticipos-devueltos/{Guid.NewGuid()}", t.Devolver("80.01"))));
        await Bien(await t.Cajero.PutAsJsonAsync($"anticipos-devueltos/{id}", t.Devolver("80", "transferencia")));
        Assert.Null(await Cola(t.Cajero, id, "devolucion_de_anticipo", t.Devolver("80", "transferencia")));

        Assert.Single((await t.Leer(t.Dueno)).Devueltos);
        // Ya se entregó el dinero sin conexión: se guarda aunque sea de más, y queda por cobrar.
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "devolucion_de_anticipo", t.Devolver("80")));
        Assert.Equal(80m, Assert.Single(await _servidor.Repositorio.Encargos(t.Id)).Falta);
    }

    [Fact]
    public async Task Solo_se_fia_a_quien_Puede_fiar_y_solo_el_Dueno_lo_decide()
    {
        var t = await Nuevo("500");
        Assert.Equal("no_puede_fiar", await t.Rechazada([0], Pago("fiado", "500")));
        var delCajero = await t.Cajero.PutAsJsonAsync($"clientes/{t.Cliente}/fiado", new { puedeFiar = true });
        Assert.Equal((HttpStatusCode.Forbidden, "solo_dueno"), (delCajero.StatusCode, await Servidor.Codigo(delCajero)));
        Assert.Equal("cliente_desconocido", await Servidor.Codigo(
            await t.Dueno.PutAsJsonAsync($"clientes/{Guid.NewGuid()}/fiado", new { puedeFiar = true })));

        await t.PonerFiado(true);
        var resultado = await t.Entregar([0], Pago("efectivo", "120"), Pago("fiado", "380"));

        Assert.Equal((380m, 380m), (D(resultado.Cliente.Saldo), D(Assert.Single(resultado.Encargo.Ventas).SaldoNuevo!)));
        Assert.Equal(380m, D((await t.ElCliente()).Saldo));
    }

    [Fact]
    public async Task El_Limite_avisa_o_bloquea_solo_la_parte_fiada_y_sin_conexion_no_detiene()
    {
        var t = await Nuevo("500", "500", "500");
        await t.PonerFiado(true, "600");
        Assert.Equal("solo_dueno", await Servidor.Codigo(await t.Cajero.PutAsJsonAsync("limite-de-fiado", new { bloquea = true })));

        await Bien(await t.Dueno.PutAsJsonAsync("limite-de-fiado", new { bloquea = true }));
        Assert.Contains("\"limiteBloquea\":true", await t.Cajero.GetStringAsync("configuracion"));
        await t.Entregar([0], Pago("fiado", "500"));
        // Ni el Dueño lo pasa: eso pide su Autorización, que todavía no existe.
        Assert.Equal("sobre_el_limite", await Servidor.Codigo(
            await t.Dueno.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", t.Venta([1], Pago("fiado", "500")))));
        await t.Entregar([1], Pago("efectivo", "400"), Pago("fiado", "100"));
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta", t.Venta([2], Pago("fiado", "500"))));
        Assert.Equal(1100m, D((await t.ElCliente()).Saldo));
    }

    [Fact]
    public async Task Con_el_Limite_en_avisar_se_puede_pasar()
    {
        var t = await Nuevo("500");
        await t.PonerFiado(true, "100");

        Assert.Equal(500m, D((await t.Entregar([0], Pago("fiado", "500"))).Cliente.Saldo));
    }

    [Fact]
    public async Task Pide_Comprobante_y_Turno_abierto_y_acepta_lo_que_ya_paso()
    {
        var t = await Nuevo("500", "300");
        await Bien(await t.Dueno.PutAsJsonAsync("metodos-de-pago/tarjeta", new { pideComprobante = true }));

        Assert.Equal("falta_comprobante", await t.Rechazada([0], Pago("tarjeta", "500")));
        var resultado = await t.Entregar([0], Con(Pago("tarjeta", "500"), "referencia", " A-77 "));
        Assert.Equal("A-77", Assert.Single(Assert.Single(resultado.Encargo.Ventas).Pagos).Referencia);

        Assert.Null(await t.Cortar("0"));
        var tarde = t.Venta([1], Pago("tarjeta", "300"));
        Assert.Equal("turno_cerrado", await t.Codigo(tarde));
        Assert.Null(await Cola(t.Cajero, Guid.NewGuid(), "venta", tarde));
    }

    [Theory]
    [InlineData("forma", "cheque")]
    [InlineData("monto", "0")]
    [InlineData("monto", "-5")]
    [InlineData("monto", "1.005")]
    [InlineData("recibido", "499")]
    [InlineData("referencia", "  ")]
    public async Task No_acepta_pagos_invalidos(string campo, string valor)
    {
        var t = await Nuevo("500");

        Assert.Equal("datos_invalidos", await Cola(t.Cajero, Guid.NewGuid(), "venta",
            t.Venta([0], Con(Pago("efectivo", "500"), campo, valor))));
        Assert.Empty((await t.Leer(t.Dueno)).Ventas);
    }

    [Fact]
    public async Task Ni_una_Venta_vacia_ni_lo_mismo_dos_veces_ni_otro_numero()
    {
        var t = await Nuevo("500");
        var bien = t.Venta([0], Pago("efectivo", "500"));

        foreach (var mala in new[]
                 {
                     t.Venta([]), t.Venta([0, 0], Pago("efectivo", "1000")),
                     t.Venta([0], Pago("efectivo", "250"), Pago("efectivo", "250")), Con(bien, "numero", "C2-0001"),
                     t.Venta([0], Con(Pago("tarjeta", "500"), "recibido", "600")),
                 })
            Assert.Equal("datos_invalidos", await Cola(t.Cajero, Guid.NewGuid(), "venta", mala));
        await t.Anticipo("1");
        Assert.Equal("numero_repetido", await Cola(t.Cajero, Guid.NewGuid(), "venta", bien)); // C1-0001
        Assert.Empty((await t.Leer(t.Dueno)).Ventas);
    }

    [Fact]
    public async Task No_toca_Existencias_y_al_entregar_todo_Encargos_se_puede_apagar()
    {
        var t = await Nuevo("500");
        var producto = Guid.NewGuid();
        await _servidor.Repositorio.CrearProducto(new(t.Id, producto, "Arroz", 58m));
        await Bien(await t.Dueno.PostAsJsonAsync("entradas", new
        {
            id = Guid.NewGuid(),
            fecha = "2026-12-30",
            lineas = new[] { new { productoId = producto, cantidad = "10", costo = "40" } },
            deQuien = "",
            nota = "",
            proveedorId = (Guid?)null,
        }));
        await t.Anotar(t.OtroEncargo, (Guid.NewGuid(), "58", producto));
        var linea = (await t.Leer(t.Dueno, t.OtroEncargo)).Lineas[0].Id;
        await Bien(await t.Cajero.PutAsync($"encargos/{t.OtroEncargo}/lineas/{linea}/llego", null));
        async Task<bool> Apagar() =>
            (await t.Dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = false })).IsSuccessStatusCode;

        // Lo apartado de un Cliente no sale con el Encargo de otro.
        Assert.Equal("linea_desconocida", await t.Codigo(t.VentaDe([(linea, "58")], [Pago("efectivo", "58")])));
        await t.Entregar([0], Pago("efectivo", "500"));
        Assert.False(await Apagar());
        await Bien(await t.Cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}",
            t.VentaDe([(linea, "58")], [Pago("efectivo", "58")], t.OtroEncargo)));

        Assert.Equal(10m, D(Assert.Single(await Servidor.Leer<Existencia[]>(await t.Dueno.GetAsync("existencias"))).Cantidad));
        Assert.True(await Apagar());
    }

    [Fact]
    public async Task Cada_Negocio_solo_toca_lo_suyo()
    {
        var (t, otro) = (await Nuevo("500"), await Nuevo("500"));

        Assert.Equal("turno_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "venta", t.Venta([0], Pago("efectivo", "500"))));
        Assert.Equal("encargo_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "venta",
            Con(otro.Venta([0], Pago("efectivo", "500")), "encargoId", t.Encargo)));
        Assert.Equal("encargo_desconocido", await Cola(otro.Dueno, Guid.NewGuid(), "devolucion_de_anticipo",
            Con(otro.Devolver("1"), "encargoId", t.Encargo)));
        Assert.Equal("cliente_desconocido", await Servidor.Codigo(
            await otro.Dueno.PutAsJsonAsync($"clientes/{t.Cliente}/fiado", new { puedeFiar = true })));
        foreach (var (ruta, datos) in new (string, object)[]
                 {
                     ($"ventas/{Guid.NewGuid()}", t.Venta([0], Pago("efectivo", "500"))),
                     ($"anticipos-devueltos/{Guid.NewGuid()}", t.Devolver("1")),
                     ($"clientes/{t.Cliente}/fiado", new { puedeFiar = true }), ("limite-de-fiado", new { bloquea = true }),
                 })
            Assert.Equal(HttpStatusCode.Unauthorized,
                (await otro.Dueno.PutAsJsonAsync($"/negocios/{t.Id}/{ruta}", datos)).StatusCode);
        Assert.Empty((await t.Leer(t.Dueno)).Ventas);
    }

    public void Dispose() => _servidor.Dispose();

    private const string Ayer = "2026-12-31T12:00:00-06:00";

    private static JsonObject Pago(string forma, string monto, string? recibido = null)
    {
        var pago = new JsonObject { ["forma"] = forma, ["monto"] = monto };
        if (recibido is not null) pago["recibido"] = recibido;
        return pago;
    }

    /// <summary>La Caja 1, con su Turno y su serie, que entrega un Encargo que ya llegó.</summary>
    private class Tienda(Guid id, HttpClient dueno, HttpClient cajero, string[] precios)
    {
        private int _numero;
        public Guid Id => id;
        public HttpClient Dueno => dueno;
        public HttpClient Cajero => cajero;
        public Guid Cliente { get; } = Guid.NewGuid();
        public Guid Encargo { get; } = Guid.NewGuid();
        public Guid OtroEncargo { get; } = Guid.NewGuid();
        public Guid[] Lineas { get; } = [.. precios.Select(_ => Guid.NewGuid())];
        public Guid Caja { get; } = Guid.NewGuid();
        public Guid PrimerTurno { get; private set; }
        public Guid Turno { get; private set; }

        /// <summary>Uno que se usó por la cola.</summary>
        public void PasarNumero() => _numero++;

        public async Task Preparar()
        {
            await Bien(await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true }));
            await Bien(await cajero.PutAsJsonAsync($"clientes/{Cliente}", new { nombre = "Marta", telefono = "5555-0101" }));
            await Anotar(Encargo, [.. Lineas.Zip(precios, (l, p) => (l, p, (Guid?)null))]);
            foreach (var l in Lineas) await Bien(await cajero.PutAsync($"encargos/{Encargo}/lineas/{l}/llego", null));
            await Bien(await dueno.PutAsync($"cajas/{Caja}", null));
            PrimerTurno = await AbrirTurno("0");
        }

        public async Task Anotar(Guid encargo, params (Guid Id, string Precio, Guid? Producto)[] lineas) =>
            await Bien(await dueno.PutAsJsonAsync($"encargos/{encargo}", new
            {
                clienteId = Cliente,
                anotadoEn = Ayer,
                lineas = lineas.Select(l => new
                {
                    id = l.Id,
                    descripcion = "Refri",
                    cantidad = "1",
                    precio = l.Precio,
                    productoId = l.Producto,
                    costoEstimado = "777.77",
                }),
            }));

        /// <summary>De otro Encargo del mismo Cliente, que todavía no llega.</summary>
        public async Task<Guid> OtraLinea()
        {
            var linea = Guid.NewGuid();
            await Anotar(OtroEncargo, (linea, "80", null));
            return linea;
        }

        public async Task<Guid> AbrirTurno(string fondo)
        {
            Turno = Guid.NewGuid();
            Assert.Null(await Cola(cajero, Turno, "turno",
                new JsonObject { ["cajaId"] = Caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = fondo }));
            return Turno;
        }

        public Task<string?> Cortar(string esperado) => Cola(cajero, Guid.NewGuid(), "corte", new JsonObject
        {
            ["turnoId"] = Turno,
            ["cortadoEn"] = Ayer,
            ["esperado"] = esperado,
            ["contado"] = esperado,
        });

        /// <summary>La Caja 2 con su Turno: un id para su Venta y su Turno.</summary>
        public async Task<(Guid, Guid)> OtraCaja()
        {
            var (caja, turno) = (Guid.NewGuid(), Guid.NewGuid());
            await Bien(await dueno.PutAsync($"cajas/{caja}", null));
            Assert.Null(await Cola(dueno, turno, "turno",
                new JsonObject { ["cajaId"] = caja, ["abiertoEn"] = Ayer, ["fondoInicial"] = "0" }));
            return (Guid.NewGuid(), turno);
        }

        public async Task Anticipo(string monto) =>
            await Bien(await cajero.PutAsJsonAsync($"anticipos/{Guid.NewGuid()}", new
            {
                encargoId = Encargo,
                turnoId = Turno,
                numero = $"C1-{++_numero:D4}",
                monto,
                metodo = "efectivo",
                recibidoEn = Ayer,
                total = "0",
                dejado = "0",
            }));

        public JsonObject Venta(int[] lineas, params JsonObject[] pagos) =>
            VentaDe([.. lineas.Select(l => (Lineas[l], precios[l]))], pagos);

        public JsonObject VentaDe((Guid Id, string Precio)[] lineas, JsonObject[] pagos, Guid? encargo = null) => new()
        {
            ["encargoId"] = encargo ?? Encargo,
            ["turnoId"] = Turno,
            ["numero"] = $"C1-{_numero + 1:D4}",
            ["vendidaEn"] = Ayer,
            ["lineas"] = new JsonArray([.. lineas.Select(l => new JsonObject { ["id"] = l.Id, ["precio"] = l.Precio })]),
            ["pagos"] = new JsonArray([.. pagos]),
        };

        public JsonObject Devolver(string monto, string metodo = "efectivo") => new()
        {
            ["encargoId"] = Encargo,
            ["turnoId"] = Turno,
            ["monto"] = monto,
            ["metodo"] = metodo,
            ["devueltoEn"] = Ayer,
        };

        public async Task<Resultado> Entregar(int[] lineas, params JsonObject[] pagos)
        {
            var resultado = await Servidor.Leer<Resultado>(
                await cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", Venta(lineas, pagos)));
            _numero++;
            return resultado;
        }

        public Task<string> Rechazada(int[] lineas, params JsonObject[] pagos) => Codigo(Venta(lineas, pagos));

        public async Task<string> Codigo(JsonObject venta) =>
            await Servidor.Codigo(await cajero.PutAsJsonAsync($"ventas/{Guid.NewGuid()}", venta));

        public async Task PonerFiado(bool puedeFiar, string? limite = null) =>
            await Bien(await dueno.PutAsJsonAsync($"clientes/{Cliente}/fiado", new { puedeFiar, limite }));

        public async Task<EncargoLeido> Leer(HttpClient usuario, Guid? encargo = null) =>
            (await Servidor.Leer<EncargoLeido[]>(await usuario.GetAsync("encargos"))).Single(e => e.Id == (encargo ?? Encargo));

        public async Task<ClienteLeido> ElCliente() =>
            (await Servidor.Leer<ClienteLeido[]>(await cajero.GetAsync("clientes"))).Single(c => c.Id == Cliente);
    }

    /// <summary>Un Encargo con una línea por precio, todas en la tienda.</summary>
    private async Task<Tienda> Nuevo(params string[] precios)
    {
        var (id, dueno, cajero) = await _servidor.NuevoNegocio();
        var t = new Tienda(id, dueno, cajero, precios);
        await t.Preparar();
        return t;
    }

    private static JsonObject Con(JsonObject datos, string campo, JsonNode valor)
    {
        var otro = datos.DeepClone().AsObject();
        otro[campo] = valor;
        return otro;
    }

    private static decimal D(string texto) => decimal.Parse(texto, CultureInfo.InvariantCulture);

    private static async Task<string?> Cola(HttpClient usuario, Guid id, string tipo, JsonObject datos) =>
        Assert.Single(await Servidor.Leer<RespuestaDeCola[]>(
            await usuario.PostAsJsonAsync("cola", new[] { new { id, tipo, datos } }))).Rechazo;

    private static async Task Bien(HttpResponseMessage respuesta) =>
        Assert.True(respuesta.IsSuccessStatusCode, await respuesta.Content.ReadAsStringAsync());
}

public class VentasEnMemoria(EnMemoria almacen) : VentasPruebas(almacen), IClassFixture<EnMemoria>;

public class VentasEnPostgres(EnPostgres almacen) : VentasPruebas(almacen), IClassFixture<EnPostgres>;
