using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

/// <summary>
/// Dinero que se sacó de la gaveta en un Turno para un Viaje. Paga las compras y los gastos: lo demás del Viaje no vuelve a
/// restar de la gaveta. Sin ViajeId, al guardarla, todavía no se veía ninguno.
/// </summary>
public record SalidaDeEfectivo(
    Guid NegocioId, Guid Id, Guid TurnoId, Guid? ViajeId, decimal Monto, Guid UsuarioId, DateTime En);

/// <summary>Algo que se pagó en el Viaje y no es mercadería. Solo resta de lo que se espera ganar: no cambia ningún Costo.</summary>
public record Gasto(Guid NegocioId, Guid Id, Guid? ViajeId, string Motivo, decimal Monto, Guid UsuarioId, DateTime En);

/// <summary>De lo más viejo a lo más nuevo.</summary>
public record DineroDelViaje(IReadOnlyList<SalidaDeEfectivo> Salidas, IReadOnlyList<Gasto> Gastos);

/// <summary>Uno ya cerrado, con las cifras de ese momento. Trae costos: nunca es para el Cajero.</summary>
public record ViajeAnterior(Guid Id, DateOnly LlegoEl, IReadOnlyList<CosaRecibida> Cosas, DineroDelViaje Dinero);

/// <summary>Sin ViajeId: todavía no se veía ninguno.</summary>
public record DatosDeSalida(Guid TurnoId, decimal Monto, DateTimeOffset En, Guid? ViajeId = null);

/// <summary>Lo que manda la app, igual por la ruta y por la cola.</summary>
public record DatosDeGasto(string? Motivo, decimal Monto, DateTimeOffset En, Guid? ViajeId = null);

/// <summary>Reglas del dinero del Viaje. Las revisa aquí, porque la cola no pasa por .SoloDueno().</summary>
public class DineroDeViajes(Sesion sesion, IRepositorio repositorio)
{
    /// <summary>
    /// El dinero ya salió de la gaveta: se guarda aunque el Turno ya se haya cortado o el Viaje ya se haya cerrado, y sin
    /// compararlo con lo que debería haber, que no se dice antes de contar.
    /// </summary>
    public async Task Sacar(Guid id, DatosDeSalida datos)
    {
        ExigirDueno();
        Encargos.ExigirPrecio(datos.Monto);
        if (await repositorio.Turno(sesion.NegocioId, datos.TurnoId) is null) throw new Rechazo("turno_desconocido");
        if (!await repositorio.GuardarSalida(new(sesion.NegocioId, id, datos.TurnoId, datos.ViajeId, datos.Monto,
                sesion.Usuario.Id, Anticipos.NoFutura(datos.En))))
            throw new Rechazo("viaje_desconocido");
    }

    public async Task AnotarGasto(Guid id, DatosDeGasto datos)
    {
        ExigirDueno();
        Encargos.ExigirPrecio(datos.Monto);
        Encargos.Exigir(datos.Motivo is not null);
        if (!await repositorio.GuardarGasto(new(sesion.NegocioId, id, datos.ViajeId, Encargos.Texto(datos.Motivo, 100)!,
                datos.Monto, sesion.Usuario.Id, Anticipos.NoFutura(datos.En))))
            throw new Rechazo("viaje_desconocido");
    }

    public async Task QuitarGasto(Guid id)
    {
        if (!await repositorio.QuitarGasto(sesion.NegocioId, id, DateTime.UtcNow))
            throw new Rechazo("gasto_desconocido", StatusCodes.Status404NotFound);
    }

    private void ExigirDueno()
    {
        if (sesion.Usuario.Rol != Rol.Dueno) throw new Rechazo("solo_dueno", StatusCodes.Status403Forbidden);
    }
}

public class SalidaDeLaCola(DineroDeViajes dinero) : IOperacionDeCola
{
    public string Tipo => "salida_de_efectivo";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) =>
        dinero.Sacar(id, datos.Deserialize<DatosDeSalida>(FormatoJson.Opciones) ?? throw new JsonException());
}

public class GastoDeLaCola(DineroDeViajes dinero) : IOperacionDeCola
{
    public string Tipo => "gasto";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) =>
        dinero.AnotarGasto(id, datos.Deserialize<DatosDeGasto>(FormatoJson.Opciones) ?? throw new JsonException());
}

public static class RutasDeDineroDelViaje
{
    /// <summary>Los que trae el historial.</summary>
    private const int Recientes = 50;

    public static void AddDineroDelViaje(this IServiceCollection servicios) => servicios
        .AddScoped<DineroDeViajes>()
        .AddScoped<IOperacionDeCola, SalidaDeLaCola>()
        .AddScoped<IOperacionDeCola, GastoDeLaCola>();

    public static void MapDineroDelViaje(this RouteGroupBuilder negocio)
    {
        negocio.MapGet("/viajes", async (Sesion sesion, IRepositorio repositorio) =>
            (await repositorio.ViajesAnteriores(sesion.NegocioId, Recientes)).Select(v => new
            {
                v.Id,
                v.LlegoEl,
                Cosas = v.Cosas.Select(c => new
                {
                    c.Cosa.EncargoId,
                    c.Cosa.LineaId,
                    c.Cosa.ProductoId,
                    c.Nombre,
                    c.ParaLaTienda,
                    c.Cantidad,
                    c.Costo,
                    c.PrecioDeVenta,
                    c.PrecioAnterior,
                    c.Referencia,
                }),
                Dinero = Ver(v.Dinero),
            })).SoloDueno().Requiere(Funcion.Compras);
        negocio.MapPut("/gastos/{id:guid}", async (Guid id, DatosDeGasto datos, DineroDeViajes dinero) =>
        {
            await dinero.AnotarGasto(id, datos);
            return new { id };
        }).SoloDueno().Requiere(Funcion.Compras);
        negocio.MapDelete("/gastos/{id:guid}", async (Guid id, DineroDeViajes dinero) =>
        {
            await dinero.QuitarGasto(id);
            return new { id };
        }).SoloDueno().Requiere(Funcion.Compras);
    }

    internal static object Ver(DineroDelViaje dinero) => new
    {
        Salidas = dinero.Salidas.Select(s => new { s.Id, s.Monto, s.En }),
        Gastos = dinero.Gastos.Select(g => new { g.Id, g.Motivo, g.Monto, g.En }),
    };
}
