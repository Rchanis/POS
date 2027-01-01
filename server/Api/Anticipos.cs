using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

public record DatosDeTurno(Guid CajaId, DateTimeOffset AbiertoEn, decimal FondoInicial);

public record DatosDeCorte(Guid TurnoId, DateTimeOffset CortadoEn, decimal Esperado, decimal Contado);

/// <summary>Lo que manda la Caja al recibir un Anticipo, igual por la ruta y por la cola.</summary>
public record DatosDeAnticipo(
    Guid EncargoId, Guid TurnoId, string Numero, decimal Monto, MetodoDePago Metodo, DateTimeOffset RecibidoEn,
    decimal Total, decimal Dejado, string? Referencia = null, Guid? FotoId = null);

/// <summary>Reglas de los Turnos de una Caja y de los Anticipos que se reciben en ellos.</summary>
public class Anticipos(Sesion sesion, IRepositorio repositorio)
{
    private const decimal Maximo = 1_000_000_000m;
    private const decimal MaximoDeSuma = 1_000_000_000_000_000_000_000m;

    public async Task Abrir(Guid id, DatosDeTurno datos)
    {
        Encargos.Exigir(datos.FondoInicial is >= 0 and < Maximo && EnCentavos(datos.FondoInicial));
        var rechazo = await repositorio.AbrirTurno(new(
            sesion.NegocioId, id, datos.CajaId, sesion.Usuario.Id, NoFutura(datos.AbiertoEn), datos.FondoInicial));
        if (rechazo is not null) throw new Rechazo(rechazo);
    }

    public async Task Cortar(DatosDeCorte datos)
    {
        Encargos.Exigir(datos.Contado is >= 0 and < Maximo && EnCentavos(datos.Contado) && EsSuma(datos.Esperado));
        if (!await repositorio.Cortar(sesion.NegocioId, datos.TurnoId,
                new(sesion.Usuario.Id, NoFutura(datos.CortadoEn), datos.Esperado, datos.Contado)))
            throw new Rechazo("turno_desconocido");
        // Repetirlo no cambia nada; otro conteo tampoco, pero se dice: un Corte no se edita ni se pierde callado.
        if (await repositorio.Turno(sesion.NegocioId, datos.TurnoId) is { Corte: { } corte }
            && (corte.Contado, corte.Esperado) != (datos.Contado, datos.Esperado))
            throw new Rechazo("turno_cerrado");
    }

    /// <summary>
    /// Por la cola el dinero ya se recibió: se guarda aunque pase de lo que falta, aunque el Turno ya se haya cortado o
    /// aunque ahora se pida Comprobante. Lo de más queda a la vista en Encargo.Sobra.
    /// </summary>
    public async Task Recibir(Guid id, DatosDeAnticipo datos, bool deLaCola)
    {
        Encargos.ExigirPrecio(datos.Monto);
        Encargos.Exigir(EsSuma(datos.Total) && EsSuma(datos.Dejado));
        var turno = await repositorio.Turno(sesion.NegocioId, datos.TurnoId) ?? throw new Rechazo("turno_desconocido");
        Encargos.Exigir(turno.EsSuNumero(datos.Numero));
        if (datos.FotoId is { } foto && await repositorio.Foto(sesion.NegocioId, foto) is null)
            throw new Rechazo("foto_desconocida");
        var referencia = Encargos.Texto(datos.Referencia, 100);
        if (!deLaCola)
        {
            if (turno.Corte is not null) throw new Rechazo("turno_cerrado");
            if (referencia is null && datos.FotoId is null
                && (await repositorio.MetodosConComprobante(sesion.NegocioId)).Contains(datos.Metodo))
                throw new Rechazo("falta_comprobante");
        }
        var rechazo = await repositorio.CrearAnticipo(new(
            sesion.NegocioId, id, datos.EncargoId, datos.TurnoId, datos.Numero, datos.Monto, datos.Metodo, referencia,
            datos.FotoId, sesion.Usuario.Id, NoFutura(datos.RecibidoEn), datos.Total, datos.Dejado),
            // Con Saldo a favor nadie ha entregado dinero: por la cola solo llega una repetición, y se revisa igual.
            soloSiCabe: !deLaCola || datos.Metodo == MetodoDePago.SaldoAFavor);
        if (rechazo is not null) throw new Rechazo(rechazo);
    }

    public Task PedirComprobante(MetodoDePago metodo, bool pedir)
    {
        Encargos.Exigir(metodo is MetodoDePago.Tarjeta or MetodoDePago.Transferencia);
        return repositorio.PedirComprobante(sesion.NegocioId, metodo, pedir);
    }

    private static bool EnCentavos(decimal monto) => decimal.Round(monto, 2) == monto;

    internal static bool EsSuma(decimal monto) => Math.Abs(monto) < MaximoDeSuma && EnCentavos(monto);

    /// <summary>La hora es la del dispositivo, porque pudo pasar sin conexión; un reloj adelantado no cuenta.</summary>
    internal static DateTime NoFutura(DateTimeOffset momento) =>
        momento.UtcDateTime is var en && en < DateTime.UtcNow ? en : DateTime.UtcNow;
}

public class TurnoDeLaCola(Anticipos anticipos) : IOperacionDeCola
{
    public string Tipo => "turno";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) =>
        anticipos.Abrir(id, datos.Deserialize<DatosDeTurno>(FormatoJson.Opciones) ?? throw new JsonException());
}

/// <summary>Hay a lo más uno por Turno: repetirlo no cambia nada, sin guardar el id de la operación.</summary>
public class CorteDeLaCola(Anticipos anticipos) : IOperacionDeCola
{
    public string Tipo => "corte";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) =>
        anticipos.Cortar(datos.Deserialize<DatosDeCorte>(FormatoJson.Opciones) ?? throw new JsonException());
}

public class AnticipoDeLaCola(Anticipos anticipos) : IOperacionDeCola
{
    public string Tipo => "anticipo";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) => anticipos.Recibir(
        id, datos.Deserialize<DatosDeAnticipo>(FormatoJson.Opciones) ?? throw new JsonException(), deLaCola: true);
}

public static class RutasDeAnticipos
{
    public static void AddAnticipos(this IServiceCollection servicios) => servicios
        .AddScoped<Anticipos>()
        .AddScoped<IOperacionDeCola, TurnoDeLaCola>()
        .AddScoped<IOperacionDeCola, CorteDeLaCola>()
        .AddScoped<IOperacionDeCola, AnticipoDeLaCola>();

    public static void MapAnticipos(this RouteGroupBuilder negocio)
    {
        negocio.MapPut("/cajas/{id:guid}", async (Guid id, Sesion sesion, IRepositorio repositorio) =>
        {
            var caja = await repositorio.RegistrarCaja(sesion.NegocioId, id);
            return new { caja.Id, caja.Nombre, caja.Serie };
        }).SoloDueno();
        negocio.MapPut("/metodos-de-pago/{metodo}", async (
            string metodo, CambioDeMetodo cambio, Anticipos anticipos, Sesion sesion, IRepositorio repositorio) =>
        {
            Encargos.Exigir(Enum.TryParse<MetodoDePago>(metodo, ignoreCase: true, out var cual) && Enum.IsDefined(cual));
            await anticipos.PedirComprobante(cual, cambio.PideComprobante);
            return await repositorio.MetodosConComprobante(sesion.NegocioId);
        }).SoloDueno();
        negocio.MapPut("/anticipos/{id:guid}", async (
            Guid id, DatosDeAnticipo datos, Anticipos anticipos, Sesion sesion, IRepositorio repositorio) =>
        {
            await anticipos.Recibir(id, datos, deLaCola: false);
            return await RutasDeEncargos.Uno(datos.EncargoId, sesion, repositorio);
        }).Requiere(Funcion.Encargos);
    }

    private record CambioDeMetodo(bool PideComprobante);
}
