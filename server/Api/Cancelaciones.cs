using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

/// <summary>
/// Lo que manda la Caja al cancelar, igual la primera vez que al repetirla. Monto, Lineas y Devueltos son lo que la persona
/// vio y decidió. Sin dinero no hay Destino; el Turno solo hace falta si sale dinero.
/// </summary>
public record DatosDeCancelacion(
    Guid EncargoId, MotivoDeCancelar Motivo, decimal Monto, IReadOnlyList<Guid> Lineas, IReadOnlyList<DatosDeDevuelto> Devueltos,
    DateTimeOffset CanceladoEn, DateOnly Fecha, DestinoDelAnticipo? Destino = null, Guid? TurnoId = null);

/// <summary>Reglas para cancelar un Encargo.</summary>
public class Cancelaciones(Sesion sesion, IRepositorio repositorio)
{
    /// <summary>
    /// Pide conexión. Por la cola solo llega una repetición, para saber qué pasó cuando se perdió la respuesta: nadie ha
    /// devuelto nada todavía, así que se revisa lo mismo que por la ruta.
    /// </summary>
    public async Task Cancelar(Guid id, DatosDeCancelacion datos)
    {
        Revisar(datos);
        // En Guatemala el día nunca va adelante del UTC.
        if (datos.Fecha > DateOnly.FromDateTime(DateTime.UtcNow))
            throw new Rechazo("fecha_futura", StatusCodes.Status400BadRequest);
        if (datos.Devueltos.Any(SaleDeLaCaja))
        {
            var turno = await repositorio.Turno(sesion.NegocioId, datos.TurnoId!.Value) ?? throw new Rechazo("turno_desconocido");
            if (turno.Corte is not null && !await YaSeHizo(id)) throw new Rechazo("turno_cerrado");
        }
        var en = Anticipos.NoFutura(datos.CanceladoEn);
        var rechazo = await repositorio.Cancelar(new(
            new(sesion.NegocioId, id, datos.EncargoId, datos.Motivo, datos.Destino, datos.Monto, sesion.Usuario.Id, en),
            datos.Fecha, datos.Lineas,
            [.. datos.Devueltos.Select(d => new AnticipoDevuelto(sesion.NegocioId, d.Id, datos.EncargoId,
                SaleDeLaCaja(d) ? datos.TurnoId : null, d.Monto, d.Metodo, sesion.Usuario.Id, en))],
            EsDueno: sesion.Usuario.Rol == Rol.Dueno));
        if (rechazo is null) return;
        throw rechazo == "cancelar_pide_dueno" ? new Rechazo(rechazo, StatusCodes.Status403Forbidden) : new Rechazo(rechazo);
    }

    private static void Revisar(DatosDeCancelacion datos)
    {
        Encargos.Exigir(datos.Lineas.Count is > 0 and <= 100 && datos.Monto >= 0 && Anticipos.EsSuma(datos.Monto));
        Encargos.Exigir(datos.Devueltos.All(d => d is not null)
            && datos.Devueltos.DistinctBy(d => d.Metodo).Count() == datos.Devueltos.Count
            && datos.Devueltos.DistinctBy(d => d.Id).Count() == datos.Devueltos.Count);
        foreach (var d in datos.Devueltos) Encargos.ExigirPrecio(d.Monto);
        Encargos.Exigir(datos.TurnoId is not null || !datos.Devueltos.Any(SaleDeLaCaja));

        Encargos.Exigir((datos.Destino is null) == (datos.Monto == 0));
        Encargos.Exigir(datos.Motivo == MotivoDeCancelar.YaNoLoQuiere || datos.Destino is null or DestinoDelAnticipo.Devolver);
        Encargos.Exigir(datos.Devueltos.Sum(d => d.Monto) == (datos.Destino == DestinoDelAnticipo.Quedarse ? 0 : datos.Monto));
        Encargos.Exigir(datos.Destino != DestinoDelAnticipo.AFavor || !datos.Devueltos.Any(SaleDeLaCaja));
    }

    private static bool SaleDeLaCaja(DatosDeDevuelto devuelto) => devuelto.Metodo != MetodoDePago.SaldoAFavor;

    private async Task<bool> YaSeHizo(Guid id) =>
        (await repositorio.Encargos(sesion.NegocioId)).Any(e => e.Cancelacion?.Id == id);
}

public class CancelacionDeLaCola(Cancelaciones cancelaciones) : IOperacionDeCola
{
    public string Tipo => "cancelacion";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) => cancelaciones.Cancelar(
        id, datos.Deserialize<DatosDeCancelacion>(FormatoJson.Opciones) ?? throw new JsonException());
}

/// <summary>Un Anticipo pagado con Saldo a favor, cuando se perdió la respuesta. Nunca usa más de lo que hay.</summary>
public class AnticipoConSaldoDeLaCola(Anticipos anticipos) : IOperacionDeCola
{
    public string Tipo => "anticipo_con_saldo_a_favor";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos)
    {
        var anticipo = datos.Deserialize<DatosDeAnticipo>(FormatoJson.Opciones) ?? throw new JsonException();
        Encargos.Exigir(anticipo.Metodo == MetodoDePago.SaldoAFavor);
        return anticipos.Recibir(id, anticipo, deLaCola: true);
    }
}

public static class RutasDeCancelaciones
{
    public static void AddCancelaciones(this IServiceCollection servicios) => servicios
        .AddScoped<Cancelaciones>()
        .AddScoped<IOperacionDeCola, CancelacionDeLaCola>()
        .AddScoped<IOperacionDeCola, AnticipoConSaldoDeLaCola>();

    /// <summary>También el Cajero, si el Encargo no tiene dinero: lo decide CancelacionPedida.Revisar.</summary>
    public static void MapCancelaciones(this RouteGroupBuilder negocio) =>
        negocio.MapPut("/cancelaciones/{id:guid}", async (
            Guid id, DatosDeCancelacion datos, Cancelaciones cancelaciones, Sesion sesion, IRepositorio repositorio) =>
        {
            await cancelaciones.Cancelar(id, datos);
            return await RutasDeVentas.EncargoYCliente(datos.EncargoId, sesion, repositorio);
        }).Requiere(Funcion.Encargos);

    internal static object? Vista(Encargo e) => e.Cancelacion is not { } c ? null : new
    {
        c.Id,
        c.Motivo,
        c.Destino,
        c.Monto,
        e.Quedado,
        c.Usuario,
        c.CanceladoEn,
    };
}
