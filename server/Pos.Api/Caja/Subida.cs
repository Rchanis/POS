using System.Text.Json;
using Pos.Api.Dominio;
using Pos.Api.Repositorios;

namespace Pos.Api.Caja;

public sealed record OperacionDeCola(Guid Id, string? Tipo, JsonElement Datos);

public sealed record PedidoSubida(List<OperacionDeCola>? Operaciones);

public sealed record Rechazo(Guid Id, string Motivo);

/// <summary>Aviso para el Dueño que generó una operación (Existencias negativas, Saldo sobre el Límite…).</summary>
public sealed record Aviso(string Codigo, string Mensaje);

/// <summary>Una operación de la cola que no se puede aplicar; se rechaza con su motivo.</summary>
public sealed class OperacionInvalida(string motivo) : Exception(motivo);

public sealed record OperacionAltaRapida(
    Guid ProductoId, string? Nombre, decimal? Precio, string? UnidadBase, string? Codigo, Guid UsuarioId, Guid? AutorizadoPor);

public sealed record OperacionActivarFiado(Guid ClienteId, Guid AutorizadoPor);

public sealed record RespuestaSubida(List<Guid> Aceptadas, List<Rechazo> Rechazadas, List<Aviso> Avisos);

/// <summary>
/// Procesa los lotes de la cola de una Caja, en orden e idempotente por UUID: una operación ya recibida se acepta
/// sin volver a aplicarla. Lo que la Caja hizo sin conexión vale aunque deje Existencias negativas o Saldos sobre el
/// Límite; el servidor solo avisa.
/// </summary>
public sealed class Subida(IRepositorios repos, TimeProvider reloj, Catalogo.Catalogo catalogo)
{
    public const string MarcaDadoDeBaja = "subida desde un dispositivo dado de baja";

    private delegate Task Aplicar(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos);

    public async Task<RespuestaSubida> Procesar(Guid negocioId, Dispositivo dispositivo, IReadOnlyList<OperacionDeCola> operaciones)
    {
        var respuesta = new RespuestaSubida([], [], []);
        foreach (var operacion in operaciones)
        {
            if (await repos.Operaciones.Obtener(negocioId, operacion.Id) is not null)
            {
                respuesta.Aceptadas.Add(operacion.Id);
                continue;
            }
            var aplicar = Aplicador(operacion.Tipo);
            if (aplicar is null)
            {
                respuesta.Rechazadas.Add(new Rechazo(operacion.Id, $"Operación desconocida: {operacion.Tipo}"));
                continue;
            }
            try
            {
                await aplicar(negocioId, dispositivo, operacion.Datos, respuesta.Avisos);
            }
            catch (JsonException e)
            {
                respuesta.Rechazadas.Add(new Rechazo(operacion.Id, $"Datos inválidos: {e.Message}"));
                continue;
            }
            catch (OperacionInvalida e)
            {
                respuesta.Rechazadas.Add(new Rechazo(operacion.Id, e.Message));
                continue;
            }
            await repos.Operaciones.Guardar(negocioId, new OperacionRecibida
            {
                Id = operacion.Id, Tipo = operacion.Tipo!, DispositivoId = dispositivo.Id, RecibidaEn = reloj.GetUtcNow(),
            });
            respuesta.Aceptadas.Add(operacion.Id);
        }
        // Los avisos quedan guardados para el Dueño, además de volver a la Caja.
        foreach (var aviso in respuesta.Avisos)
            await repos.Avisos.Guardar(negocioId, new AvisoGuardado { Id = Guid.NewGuid(), Codigo = aviso.Codigo, Mensaje = aviso.Mensaje, Fecha = reloj.GetUtcNow() });
        return respuesta;
    }

    private Aplicar? Aplicador(string? tipo) => tipo switch
    {
        "venta" => RegistrarVenta,
        "aperturaTurno" => AbrirTurno,
        "movimientoEfectivo" => RegistrarMovimiento,
        "corteCaja" => Cortar,
        "altaRapida" => AltaRapida,
        "activarFiado" => ActivarFiado,
        "abono" => RegistrarAbono,
        _ => null,
    };

    private async Task RegistrarMovimiento(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var movimiento = Leer<MovimientoEfectivo>(datos);
        var turno = await TurnoDeLaCaja(negocioId, dispositivo, movimiento.TurnoId);
        await repos.Turnos.Guardar(negocioId, turno with { Movimientos = [.. turno.Movimientos, movimiento] });
    }

    private async Task Cortar(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var corte = Leer<CorteCaja>(datos);
        var turno = await TurnoDeLaCaja(negocioId, dispositivo, corte.TurnoId);
        if (turno.Corte is not null) throw new OperacionInvalida("El Turno ya tiene su Corte de caja; no se edita.");
        await repos.Turnos.Guardar(negocioId, turno with { Corte = corte });
    }

    /// <summary>La cola sube en orden, así que la apertura del Turno siempre llega antes que lo demás.</summary>
    private async Task<Turno> TurnoDeLaCaja(Guid negocioId, Dispositivo dispositivo, Guid turnoId) =>
        await repos.Turnos.Obtener(negocioId, turnoId) is { } turno && turno.CajaId == dispositivo.Id
            ? turno
            : throw new OperacionInvalida("El Turno no existe en esta Caja.");

    private async Task RegistrarVenta(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var venta = Leer<Venta>(datos) with { CajaId = dispositivo.Id, RecibidaEn = reloj.GetUtcNow() };
        // Lo que sube tarde desde un dispositivo dado de baja vale, pero queda marcado.
        if (dispositivo.DadoDeBajaEn is not null && !venta.Marcas.Contains(MarcaDadoDeBaja))
            venta = venta with { Marcas = [.. venta.Marcas, MarcaDadoDeBaja] };
        if (await repos.Dispositivos.Obtener(negocioId, dispositivo.Id) is { } guardado)
            await repos.Dispositivos.Guardar(negocioId, guardado with { UltimoTicket = venta.Numero });
        var productos = new Dictionary<Guid, Producto>();
        var movimientos = new List<MovimientoInventario>();
        var lineas = new List<LineaVenta>();
        foreach (var linea in venta.Lineas)
        {
            if (linea.ProductoId is not { } productoId) { lineas.Add(linea); continue; }
            if (!productos.TryGetValue(productoId, out var producto))
            {
                producto = await repos.Productos.Obtener(negocioId, productoId);
                if (producto is null) { lineas.Add(linea); continue; }
            }
            // Cada línea guarda el Costo del momento; el de una Presentación es Costo base × Equivalencia.
            var equivalencia = Existencias.EquivalenciaDeLinea(producto, linea);
            lineas.Add(linea with { Costo = producto.Costo * equivalencia });
            // Con su primer movimiento la Unidad base del Producto queda fija.
            producto = producto with { TieneMovimientos = true };
            if (producto.LlevaExistencias)
            {
                // La Venta vale aunque las Existencias queden negativas: solo se avisa al Dueño.
                var cantidad = linea.Cantidad * equivalencia;
                producto = producto with { Existencias = producto.Existencias - cantidad };
                movimientos.Add(new MovimientoInventario
                {
                    Id = Guid.NewGuid(), ProductoId = productoId, Tipo = "venta", ReferenciaId = venta.Id,
                    Cantidad = -cantidad, ExistenciasDespues = producto.Existencias, Costo = producto.Costo,
                    UsuarioId = venta.UsuarioId, UsuarioNombre = venta.UsuarioNombre, FechaHora = venta.FechaHora,
                });
            }
            productos[productoId] = producto;
        }
        await AplicarFiado(negocioId, venta, avisos);
        await repos.Ventas.Guardar(negocioId, venta with { Lineas = lineas });
        foreach (var movimiento in movimientos) await repos.Movimientos.Guardar(negocioId, movimiento);
        foreach (var producto in productos.Values)
        {
            await repos.Productos.Guardar(negocioId, producto);
            if (producto.LlevaExistencias && producto.Existencias < 0)
                avisos.Add(new Aviso("existencias_negativas", $"{producto.Nombre} quedó con Existencias negativas ({producto.Existencias:0.###})."));
        }
    }

    /// <summary>La parte fiada sube el Saldo del Cliente. Vale aunque el Dueño le haya quitado el Fiado: solo avisa.</summary>
    private async Task AplicarFiado(Guid negocioId, Venta venta, List<Aviso> avisos)
    {
        var fiado = venta.Pagos.Where(p => p.Metodo == Configuracion.Fiado).Sum(p => p.Monto);
        if (fiado == 0) return;
        if (venta.ClienteId is not { } clienteId || await repos.Clientes.Obtener(negocioId, clienteId) is not { } cliente)
            throw new OperacionInvalida("Una Venta al Fiado necesita un Cliente registrado.");
        if (!cliente.PuedeFiar)
            avisos.Add(new Aviso("fiado_sin_permiso", $"Se le fió a {cliente.Nombre}, que no tiene \"Puede fiar\"."));
        cliente = cliente with { Saldo = cliente.Saldo + fiado, SaldoAl = reloj.GetUtcNow() };
        if (cliente.LimiteFiado is { } limite && cliente.Saldo > limite)
            avisos.Add(new Aviso("sobre_limite",
                $"{cliente.Nombre} quedó en Q{cliente.Saldo:0.00}, sobre su Límite de Q{limite:0.00}" +
                (venta.Marcas.Contains("autorizada sobre el límite") ? " (autorizada sobre el límite)." : ".")));
        await repos.Clientes.Guardar(negocioId, cliente);
        await repos.Cuentas.Guardar(negocioId, new MovimientoDeCuenta
        {
            Id = Guid.NewGuid(), ClienteId = clienteId, Tipo = "fiado", Monto = fiado, SaldoDespues = cliente.Saldo,
            ReferenciaId = venta.Id, Numero = venta.Numero, FechaHora = venta.FechaHora,
        });
    }

    /// <summary>Un Abono baja el Saldo. Sin conexión pudo pasar del Saldo: lo que sobra queda como Saldo a favor.</summary>
    private async Task RegistrarAbono(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var abono = Leer<Abono>(datos);
        if (abono.Monto <= 0) throw new OperacionInvalida("Un Abono necesita un monto mayor que cero.");
        if (await repos.Clientes.Obtener(negocioId, abono.ClienteId) is not { } cliente)
            throw new OperacionInvalida("El Cliente no existe.");
        var turno = await TurnoDeLaCaja(negocioId, dispositivo, abono.TurnoId);
        cliente = cliente with { Saldo = cliente.Saldo - abono.Monto, SaldoAl = reloj.GetUtcNow() };
        if (cliente.Saldo < 0)
            avisos.Add(new Aviso("saldo_a_favor", $"{cliente.Nombre} quedó con Saldo a favor de Q{-cliente.Saldo:0.00}."));
        await repos.Clientes.Guardar(negocioId, cliente);
        await repos.Turnos.Guardar(negocioId, turno with { Abonos = [.. turno.Abonos, abono] });
        await repos.Cuentas.Guardar(negocioId, new MovimientoDeCuenta
        {
            Id = Guid.NewGuid(), ClienteId = cliente.Id, Tipo = "abono", Monto = -abono.Monto, SaldoDespues = cliente.Saldo,
            ReferenciaId = abono.Id, Numero = abono.Numero, Metodo = abono.Metodo, FechaHora = abono.FechaHora,
        });
    }

    /// <summary>El Dueño activó "Puede fiar" con su PIN en la Caja, también sin conexión.</summary>
    private async Task ActivarFiado(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var activar = Leer<OperacionActivarFiado>(datos);
        if (await repos.Clientes.Obtener(negocioId, activar.ClienteId) is not { } cliente)
            throw new OperacionInvalida("El Cliente no existe.");
        if (await repos.Usuarios.Obtener(activar.AutorizadoPor) is not { Rol: Rol.Dueno } dueno || dueno.NegocioId != negocioId)
            throw new OperacionInvalida("Solo un Dueño autoriza el Fiado.");
        await repos.Clientes.Guardar(negocioId, cliente with { PuedeFiar = true });
    }

    /// <summary>Alta rápida hecha en la Caja (también sin conexión): nombre, precio y Unidad base; el id lo puso la Caja.</summary>
    private async Task AltaRapida(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var alta = Leer<OperacionAltaRapida>(datos);
        if (string.IsNullOrWhiteSpace(alta.Nombre) || alta.Precio is not > 0)
            throw new OperacionInvalida("El Alta rápida necesita nombre y precio.");
        var unidades = await catalogo.Unidades(negocioId);
        if (alta.UnidadBase is null || !unidades.TryGetValue(alta.UnidadBase, out var unidad))
            throw new OperacionInvalida($"Unidad desconocida: {alta.UnidadBase}");
        if (await repos.Productos.Obtener(negocioId, alta.ProductoId) is not null) return;
        await repos.Productos.Guardar(negocioId, new Producto
        {
            Id = alta.ProductoId, Nombre = alta.Nombre.Trim(), UnidadBase = unidad, Precio = alta.Precio,
            Codigo = string.IsNullOrWhiteSpace(alta.Codigo) ? null : alta.Codigo.Trim(), AltaRapida = true,
        });
    }

    private async Task AbrirTurno(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var turno = Leer<Turno>(datos) with { CajaId = dispositivo.Id };
        await repos.Turnos.Guardar(negocioId, turno);
    }

    private static T Leer<T>(JsonElement datos) =>
        datos.Deserialize<T>(Json.Opciones) ?? throw new JsonException("vacío");
}
