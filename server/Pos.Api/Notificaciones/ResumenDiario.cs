using System.Globalization;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Reportes;
using Pos.Api.Repositorios;
using Pos.Api.Ventas;

namespace Pos.Api.Notificaciones;

public sealed record ResumenDiario(
    DateOnly Fecha, decimal VentasNetas, int NumeroDeVentas, decimal Ganancia, decimal DiferenciaDeCortes, int Anulaciones, int Devoluciones,
    int ExistenciasBajas, int TurnosAbiertos)
{
    public string Titulo(string negocio) => $"Resumen del día · {negocio}";

    public string Texto() => string.Join("\n",
        $"Ventas netas: {Q(VentasNetas)} ({NumeroDeVentas} Ventas)",
        $"Ganancia: {Q(Ganancia)}",
        $"Cortes: {(DiferenciaDeCortes == 0 ? "cuadran" : DiferenciaDeCortes < 0 ? $"faltan {Q(-DiferenciaDeCortes)}" : $"sobran {Q(DiferenciaDeCortes)}")}",
        $"Anulaciones: {Anulaciones} · Devoluciones: {Devoluciones}",
        $"Existencias bajas: {ExistenciasBajas}",
        $"Turnos abiertos: {TurnosAbiertos}");

    private static string Q(decimal monto) => "Q" + monto.ToString("#,##0.00", CultureInfo.InvariantCulture);
}

public sealed record PedidoRegistroNotificaciones(string? Token, string? Plataforma);

public sealed record PedidoAjustesResumen(bool Encendido, string? Hora);

/// <summary>Ticket 44: el Resumen diario. Los dispositivos del Dueño se registran; el servidor lo manda a la hora elegida.</summary>
public static class RutasDeResumenDiario
{
    private static readonly TimeSpan Guatemala = TimeSpan.FromHours(-6);

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var negocio = rutas.GrupoDelNegocio();

        // Cada dispositivo donde entra un Dueño registra su token de FCM; si el token ya estaba, se actualiza.
        negocio.MapPost("/notificaciones/registro", async (Guid negocioId, PedidoRegistroNotificaciones pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Token)) return Errores.FaltanCampos(["token"]);
            var existente = (await repos.Notificaciones.Todos(negocioId)).FirstOrDefault(d => d.Token == pedido.Token);
            await repos.Notificaciones.Guardar(negocioId, new DispositivoDeNotificacion
            {
                Id = existente?.Id ?? Guid.NewGuid(), UsuarioId = http.SesionActual().UsuarioId, Token = pedido.Token,
                Plataforma = pedido.Plataforma, Actualizado = reloj.GetUtcNow(),
            });
            return Results.NoContent();
        }).SoloDueno();

        negocio.MapGet("/resumen-diario/ajustes", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Negocios.Obtener(negocioId))!.Configuracion.ResumenDiario)).SoloDueno();

        negocio.MapPut("/resumen-diario/ajustes", async (Guid negocioId, PedidoAjustesResumen pedido, IRepositorios repos) =>
        {
            if (!TimeOnly.TryParseExact(pedido.Hora, "HH:mm", out _))
                return Errores.Invalido("hora_invalida", "La hora va como 21:00.");
            var actual = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(actual with
            {
                Configuracion = actual.Configuracion with { ResumenDiario = new AjustesDeResumenDiario(pedido.Encendido, pedido.Hora!) },
            });
            return Results.NoContent();
        }).SoloDueno();

        negocio.MapGet("/resumen-diario", async (Guid negocioId, DateOnly? fecha, IRepositorios repos, TimeProvider reloj) =>
            Results.Ok(await Armar(repos, negocioId, fecha ?? Hoy(reloj.GetUtcNow()), reloj.GetUtcNow()))).SoloDueno();
    }

    public static DateOnly Hoy(DateTimeOffset ahora) => DateOnly.FromDateTime(ahora.ToOffset(Guatemala).DateTime);

    public static TimeOnly HoraEnGuatemala(DateTimeOffset ahora) => TimeOnly.FromDateTime(ahora.ToOffset(Guatemala).DateTime);

    public static async Task<ResumenDiario> Armar(IRepositorios repos, Guid negocioId, DateOnly fecha, DateTimeOffset ahora)
    {
        var filtro = new FiltroDeReporte(fecha, fecha, null, null);
        var resumen = await RutasDeReportes.Resumen(repos, negocioId, filtro, ahora);
        var ganancia = await RutasDeReportes.Ganancia(repos, negocioId, filtro);
        var cortes = await RutasDeReportes.Cortes(repos, negocioId, filtro);
        var anulacionesYDevoluciones = await RutasDeReportes.AnulacionesYDevoluciones(repos, negocioId, filtro);
        var bajas = (await repos.Productos.Todos(negocioId)).Count(Existencias.EsBaja);
        var abiertos = (await repos.Turnos.Todos(negocioId)).Count(t => t.Corte is null);
        return new ResumenDiario(fecha, resumen.VentasNetas, resumen.NumeroDeVentas, ganancia.Ganancia, cortes.Cortes.Sum(c => c.Diferencia),
            anulacionesYDevoluciones.Count(x => x.Tipo == "anulacion"), anulacionesYDevoluciones.Count(x => x.Tipo == "devolucion"), bajas, abiertos);
    }
}

/// <summary>
/// Revisa cada minuto qué Negocios ya llegaron a su hora del Resumen diario (en Guatemala) y se lo manda a los dispositivos
/// de sus Dueños activos, una vez por día.
/// </summary>
public sealed class EnvioDeResumenDiario(IRepositorios repos, INotificaciones notificaciones, TimeProvider reloj, IConfiguration configuracion,
    ILogger<EnvioDeResumenDiario> registro) : BackgroundService
{
    public async Task Revisar()
    {
        var ahora = reloj.GetUtcNow();
        var hoy = RutasDeResumenDiario.Hoy(ahora);
        var hora = RutasDeResumenDiario.HoraEnGuatemala(ahora);
        foreach (var negocio in await repos.Negocios.Todos())
        {
            var ajustes = negocio.Configuracion.ResumenDiario;
            if (!ajustes.Encendido || negocio.Configuracion.ResumenDiarioEnviado == hoy) continue;
            if (!TimeOnly.TryParseExact(ajustes.Hora, "HH:mm", out var cuando) || hora < cuando) continue;
            // Se marca antes de mandar: si algo falla, no se repite cada minuto.
            await repos.Negocios.Actualizar(negocio with { Configuracion = negocio.Configuracion with { ResumenDiarioEnviado = hoy } });
            var duenos = (await repos.Usuarios.Todos(negocio.Id)).Where(u => u.Rol == Rol.Dueno && u.Activo).Select(u => u.Id).ToHashSet();
            var tokens = (await repos.Notificaciones.Todos(negocio.Id)).Where(d => duenos.Contains(d.UsuarioId)).Select(d => d.Token).Distinct().ToList();
            if (tokens.Count == 0) continue;
            var resumen = await RutasDeResumenDiario.Armar(repos, negocio.Id, hoy, ahora);
            foreach (var token in tokens)
            {
                try
                {
                    await notificaciones.Enviar(token, resumen.Titulo(negocio.Nombre), resumen.Texto());
                }
                catch (Exception e)
                {
                    registro.LogWarning(e, "No se pudo mandar el Resumen diario a un dispositivo de {Negocio}", negocio.Id);
                }
            }
        }
    }

    protected override async Task ExecuteAsync(CancellationToken alto)
    {
        if (configuracion["ResumenDiario:Automatico"] == "false") return;
        using var cada = new PeriodicTimer(TimeSpan.FromMinutes(1), reloj);
        while (await cada.WaitForNextTickAsync(alto))
        {
            try
            {
                await Revisar();
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                registro.LogError(e, "Falló la revisión del Resumen diario");
            }
        }
    }
}
