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

public sealed record RespuestaSubida(List<Guid> Aceptadas, List<Rechazo> Rechazadas, List<Aviso> Avisos);

/// <summary>
/// Procesa los lotes de la cola de una Caja, en orden e idempotente por UUID: una operación ya recibida se acepta
/// sin volver a aplicarla. Lo que la Caja hizo sin conexión vale aunque deje Existencias negativas o Saldos sobre el
/// Límite; el servidor solo avisa.
/// </summary>
public sealed class Subida(IRepositorios repos, TimeProvider reloj)
{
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
        return respuesta;
    }

    private Aplicar? Aplicador(string? tipo) => tipo switch
    {
        "venta" => RegistrarVenta,
        "aperturaTurno" => AbrirTurno,
        "movimientoEfectivo" => RegistrarMovimiento,
        "corteCaja" => Cortar,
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
        await repos.Ventas.Guardar(negocioId, venta);
        foreach (var productoId in venta.Lineas.Select(l => l.ProductoId).OfType<Guid>().Distinct())
        {
            // Con su primer movimiento la Unidad base del Producto queda fija.
            if (await repos.Productos.Obtener(negocioId, productoId) is { TieneMovimientos: false } producto)
                await repos.Productos.Guardar(negocioId, producto with { TieneMovimientos = true });
        }
    }

    private async Task AbrirTurno(Guid negocioId, Dispositivo dispositivo, JsonElement datos, List<Aviso> avisos)
    {
        var turno = Leer<Turno>(datos) with { CajaId = dispositivo.Id };
        await repos.Turnos.Guardar(negocioId, turno);
    }

    private static T Leer<T>(JsonElement datos) =>
        datos.Deserialize<T>(Json.Opciones) ?? throw new JsonException("vacío");
}
