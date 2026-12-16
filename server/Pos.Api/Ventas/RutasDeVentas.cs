using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Ventas;

public sealed record PedidoNota(string? Nota);

public sealed record PedidoAnulacion(string? Motivo, Guid? AutorizadoPor);

public sealed record PedidoLineaDevuelta(int Indice, decimal Cantidad, string? Destino);

public sealed record PedidoDevolucion(
    Guid? TurnoId, string? Metodo, Guid? AutorizadoPor, List<PedidoLineaDevuelta>? Lineas, bool ASaldoAFavor = false);

public sealed record VentaResumen(Guid Id, string Numero, DateTimeOffset FechaHora, decimal Total, string Estado, bool SinComprobante = false);

/// <summary>Las Ventas que subieron las Cajas, para el Dueño.</summary>
public static class RutasDeVentas
{
    /// <summary>La Caja marca así la Venta cobrada sin el Comprobante de pago que el método pide.</summary>
    public const string MarcaComprobantePendiente = "comprobante pendiente";

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var ventas = rutas.GrupoDelNegocio().MapGroup("/ventas");

        // Con desde y hasta, las del periodo; con sinComprobante, las que esperan su Comprobante de pago.
        ventas.MapGet("", async (Guid negocioId, DateOnly? desde, DateOnly? hasta, bool? sinComprobante, IRepositorios repos) =>
            Results.Ok((await repos.Ventas.Todos(negocioId))
                .Where(v => desde is null || RutasParaFacturar.DiaEnGuatemala(v.FechaHora) >= desde)
                .Where(v => hasta is null || RutasParaFacturar.DiaEnGuatemala(v.FechaHora) <= hasta)
                .Where(v => sinComprobante != true || v.Marcas.Contains(MarcaComprobantePendiente))
                .OrderByDescending(v => v.FechaHora)
                .Select(v => new VentaResumen(v.Id, v.Numero, v.FechaHora, v.Total, v.Estado, v.Marcas.Contains(MarcaComprobantePendiente)))))
            .SoloDueno();

        ventas.MapGet("/{ventaId:guid}", async (Guid negocioId, Guid ventaId, IRepositorios repos) =>
            await repos.Ventas.Obtener(negocioId, ventaId) is { } venta ? Results.Ok(venta) : Errores.NoEncontrado("la Venta"))
            .SoloDueno();

        // El Cajero encuentra otras Ventas solo por número (o escaneando el Ticket), sin Costo.
        ventas.MapGet("/numero/{numero}", async (Guid negocioId, string numero, HttpContext http, IRepositorios repos) =>
        {
            var venta = (await repos.Ventas.Todos(negocioId)).FirstOrDefault(v => v.Numero == numero);
            if (venta is null) return Errores.NoEncontrado("la Venta");
            return Results.Ok(SinCostoSiEsCajero(http, venta));
        });

        // Las Ventas de un Cliente, de la más nueva a la más vieja, para encontrar la que se anula o devuelve.
        ventas.MapGet("/cliente/{clienteId:guid}", async (Guid negocioId, Guid clienteId, HttpContext http, IRepositorios repos) =>
            Results.Ok((await repos.Ventas.Todos(negocioId))
                .Where(v => v.ClienteId == clienteId)
                .OrderByDescending(v => v.FechaHora)
                .Take(50)
                .Select(v => SinCostoSiEsCajero(http, v))));

        // Anulación: la Venta entera, con conexión, con motivo y Autorización del Dueño, mientras su Turno siga abierto.
        ventas.MapPost("/{ventaId:guid}/anular", async (Guid negocioId, Guid ventaId, PedidoAnulacion pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Motivo) || pedido.AutorizadoPor is not { } autorizadoPor)
                return Errores.FaltanCampos(["motivo", "autorizadoPor"]);
            var sesion = http.SesionActual();
            if (await repos.Usuarios.Obtener(autorizadoPor) is not { Rol: Rol.Dueno, Activo: true } dueno || dueno.NegocioId != negocioId)
                return Errores.Respuesta(StatusCodes.Status403Forbidden, "sin_autorizacion", "La Anulación la autoriza un Dueño.");
            // Si la Venta no está es que todavía no subió desde la Caja.
            if (await repos.Ventas.Obtener(negocioId, ventaId) is not { } venta) return Errores.NoEncontrado("la Venta");
            if (venta.Estado == "anulada") return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_anulada", "La Venta ya está anulada.");
            // Anular encima de una Devolución regresaría dos veces lo devuelto; lo que falta se devuelve.
            if (venta.Devoluciones.Count > 0)
                return Errores.Respuesta(StatusCodes.Status409Conflict, "con_devoluciones",
                    "La Venta ya tiene Devoluciones: no se puede anular, devuelve lo que falta.");
            if (await repos.Turnos.Obtener(negocioId, venta.TurnoId) is not { Corte: null })
                return Errores.Respuesta(StatusCodes.Status409Conflict, "turno_cerrado", "El Turno de la Venta ya tiene su Corte de caja.");
            var pidio = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var ahora = reloj.GetUtcNow();
            var pendienteFel = RutasParaFacturar.PendienteAl(venta, anular: true);
            venta = venta with
            {
                Estado = "anulada",
                Anulacion = new Anulacion(pedido.Motivo.Trim(), sesion.UsuarioId, pidio?.Nombre ?? "", dueno.Id, dueno.Nombre, ahora),
                PendientesFel = pendienteFel is null ? venta.PendientesFel : [.. venta.PendientesFel, new PendienteFel(Guid.NewGuid(), pendienteFel, ahora)],
            };
            await repos.Ventas.Guardar(negocioId, venta);
            await Regresos.RegresarAExistencias(repos, negocioId, venta, venta.Lineas.Select(l => (l, l.Cantidad)),
                "anulacion", venta.Id, sesion.UsuarioId, pidio?.Nombre ?? "", ahora);
            // Lo fiado que todavía no se había devuelto sale del Saldo; el efectivo deja de contar en el esperado.
            if (FiadoPendiente(venta) is > 0 and var fiado && venta.ClienteId is { } clienteId)
                await Regresos.BajarSaldo(repos, negocioId, clienteId, fiado, "anulacion", venta.Id, venta.Numero, ahora);
            return Results.Ok(SinCostoSiEsCajero(http, venta));
        });

        // Devolución por línea y Cantidad, con conexión y Autorización del Dueño. El dinero sale del Turno abierto
        // de la Caja donde se hace; los cortes cerrados no cambian.
        ventas.MapPost("/{ventaId:guid}/devoluciones", async (Guid negocioId, Guid ventaId, PedidoDevolucion pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.TurnoId is not { } turnoId || string.IsNullOrWhiteSpace(pedido.Metodo) || pedido.AutorizadoPor is not { } autorizadoPor
                || pedido.Lineas is not { Count: > 0 } pedidas)
                return Errores.FaltanCampos(["turnoId", "metodo", "autorizadoPor", "lineas"]);
            var sesion = http.SesionActual();
            if (await repos.Usuarios.Obtener(autorizadoPor) is not { Rol: Rol.Dueno, Activo: true } dueno || dueno.NegocioId != negocioId)
                return Errores.Respuesta(StatusCodes.Status403Forbidden, "sin_autorizacion", "La Devolución la autoriza un Dueño.");
            if (await repos.Ventas.Obtener(negocioId, ventaId) is not { } venta) return Errores.NoEncontrado("la Venta");
            if (venta.Estado == "anulada") return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_anulada", "La Venta está anulada.");
            if (await repos.Turnos.Obtener(negocioId, turnoId) is not { Corte: null } turno)
                return Errores.Respuesta(StatusCodes.Status409Conflict, "turno_cerrado", "La Devolución sale de un Turno abierto.");
            var metodo = pedido.Metodo.Trim();
            if (metodo != Configuracion.Efectivo && venta.Pagos.All(p => p.Metodo != metodo))
                return Errores.Invalido("metodo_invalido", "El dinero sale por el mismo método de la Venta o en efectivo.");

            var lineas = new List<LineaDevuelta>();
            foreach (var pedida in pedidas)
            {
                if (pedida.Indice < 0 || pedida.Indice >= venta.Lineas.Count)
                    return Errores.Invalido("linea_invalida", "La línea no es de esta Venta.");
                var destino = pedida.Destino ?? "existencias";
                if (destino is not ("existencias" or "merma" or "vencido" or "dano"))
                    return Errores.Invalido("destino_invalido", "Regresa a Existencias o va a pérdida como Merma, vencido o Daño.");
                var linea = venta.Lineas[pedida.Indice];
                var yaDevuelto = venta.Devoluciones.SelectMany(d => d.Lineas).Where(l => l.Indice == pedida.Indice).Sum(l => l.Cantidad)
                    + lineas.Where(l => l.Indice == pedida.Indice).Sum(l => l.Cantidad);
                if (pedida.Cantidad <= 0 || pedida.Cantidad > linea.Cantidad - yaDevuelto)
                    return Errores.Invalido("cantidad_invalida", $"De {linea.Descripcion} quedan {linea.Cantidad - yaDevuelto:0.###} por devolver.");
                var monto = Math.Round(linea.Total * pedida.Cantidad / linea.Cantidad, 2, MidpointRounding.AwayFromZero);
                lineas.Add(new LineaDevuelta(pedida.Indice, linea.Descripcion, pedida.Cantidad, linea.Unidad, monto, destino));
            }

            var pidio = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var ahora = reloj.GetUtcNow();
            var total = lineas.Sum(l => l.Monto);
            // Primero se resta lo fiado del Saldo; lo que sobra sale en dinero o, si se pide y puede fiar, queda como Saldo a favor.
            var aCuenta = Math.Min(total, FiadoPendiente(venta));
            Cliente? cliente = venta.ClienteId is { } id ? await repos.Clientes.Obtener(negocioId, id) : null;
            if (pedido.ASaldoAFavor && total > aCuenta)
            {
                if (cliente is not { PuedeFiar: true })
                    return Errores.Respuesta(StatusCodes.Status409Conflict, "sin_puede_fiar", "Solo un Cliente con \"Puede fiar\" queda con Saldo a favor.");
                aCuenta = total;
            }
            var devolucionId = Guid.NewGuid();
            decimal? saldoNuevo = null;
            if (aCuenta > 0 && cliente is not null)
                saldoNuevo = await Regresos.BajarSaldo(repos, negocioId, cliente.Id, aCuenta, "devolucion", devolucionId, venta.Numero, ahora);
            var devolucion = new Devolucion
            {
                Id = devolucionId, VentaId = venta.Id, VentaNumero = venta.Numero, TurnoId = turno.Id, Lineas = lineas,
                Monto = total, ACuenta = aCuenta, Dinero = total - aCuenta, Metodo = metodo,
                ClienteId = venta.ClienteId, SaldoNuevo = saldoNuevo,
                PedidoPor = sesion.UsuarioId, PedidoPorNombre = pidio?.Nombre ?? "", AutorizadoPor = dueno.Id, Fecha = ahora,
                PendienteFel = RutasParaFacturar.PendienteAl(venta, anular: false),
            };
            await repos.Ventas.Guardar(negocioId, venta with
            {
                Devoluciones = [.. venta.Devoluciones, devolucion],
                PendientesFel = devolucion.PendienteFel is { } tipo
                    ? [.. venta.PendientesFel, new PendienteFel(Guid.NewGuid(), tipo, ahora, devolucion.Id)]
                    : venta.PendientesFel,
            });
            await repos.Turnos.Guardar(negocioId, turno with { Devoluciones = [.. turno.Devoluciones, devolucion] });
            await Regresos.RegresarAExistencias(repos, negocioId, venta,
                lineas.Where(l => l.Destino == "existencias").Select(l => (venta.Lineas[l.Indice], l.Cantidad)),
                "devolucion", devolucion.Id, sesion.UsuarioId, pidio?.Nombre ?? "", ahora);
            return Results.Ok(devolucion);
        });

        // El Dueño agrega notas al corte; el corte en sí sigue sin poder editarse.
        rutas.GrupoDelNegocio().MapPost("/turnos/{turnoId:guid}/notas", async (Guid negocioId, Guid turnoId, PedidoNota pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nota)) return Errores.FaltanCampos(["nota"]);
            if (await repos.Turnos.Obtener(negocioId, turnoId) is not { } turno) return Errores.NoEncontrado("el Turno");
            if (turno.Corte is null) return Errores.Respuesta(StatusCodes.Status409Conflict, "sin_corte", "El Turno todavía no tiene corte.");
            var nota = new NotaDelCorte(pedido.Nota.Trim(), http.SesionActual().UsuarioId, reloj.GetUtcNow());
            await repos.Turnos.Guardar(negocioId, turno with { NotasDelCorte = [.. turno.NotasDelCorte, nota] });
            return Results.NoContent();
        }).SoloDueno();

        rutas.GrupoDelNegocio().MapGet("/turnos", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Turnos.Todos(negocioId)).OrderByDescending(t => t.AbiertoEn)))
            .SoloDueno();
    }

    /// <summary>Lo fiado de la Venta que todavía no regresó al Saldo con una Devolución.</summary>
    private static decimal FiadoPendiente(Venta venta) =>
        venta.Pagos.Where(p => p.Metodo == Configuracion.Fiado).Sum(p => p.Monto) - venta.Devoluciones.Sum(d => d.ACuenta);

    private static Venta SinCostoSiEsCajero(HttpContext http, Venta venta) =>
        http.SesionActual().Rol == Rol.Dueno ? venta : venta with { Lineas = venta.Lineas.Select(l => l with { Costo = null }).ToList() };
}
