using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using Pos.Repositorio;

namespace Pos;

/// <summary>A dónde va una cosa comprada cuando llega a la tienda.</summary>
public enum Destino
{
    /// <summary>Para el Cliente que la encargó; no entra a Existencias.</summary>
    Apartado,
    Existencias,
    /// <summary>Se marcó "Llegó" o se entregó antes, o entró a Existencias al cancelarse: no se suma otra vez, solo guarda su Costo.</summary>
    YaEstaba,
}

/// <summary>De dónde sale el precio con que se compara lo pagado. Como Referencia en la app (revision_de_precios.dart).</summary>
public enum Referencia { Confirmado, UltimoPrecio, CostoEstimado }

/// <summary>
/// Algo comprado en el Viaje. Sin ProductoId es algo descrito en un Encargo. El Costo es lo que se pagó por cada uno, y
/// puede faltar. PrecioDeVenta es el del Cliente o, si es para la tienda, el del Producto.
/// </summary>
public record CosaPorLlegar(
    Cosa Cosa, Guid? ProductoId, string Nombre, decimal Cantidad, decimal PrecioDeVenta, Guid? ProveedorId, decimal? Costo,
    Destino Destino)
{
    /// <summary>Por cada uno, el precio con que se compara el Costo; nulo si no hay ninguno.</summary>
    public decimal? PrecioAnterior { get; private init; }
    public Referencia? Referencia { get; private init; }

    /// <summary>
    /// El precio confirmado en ese Proveedor antes de comprar; si no hay, el último precio en él o el costo estimado del
    /// Encargo.
    /// </summary>
    public CosaPorLlegar ComparadaCon(decimal? confirmado, decimal? ultimoPrecio, decimal? costoEstimado) => this with
    {
        PrecioAnterior = confirmado ?? ultimoPrecio ?? costoEstimado,
        Referencia = confirmado is not null ? Pos.Referencia.Confirmado
            : ultimoPrecio is not null ? Pos.Referencia.UltimoPrecio
            : costoEstimado is not null ? Pos.Referencia.CostoEstimado : null,
    };

    public static Destino DestinoDe(EstadoDeLinea? deEncargo, bool yaEntro) => deEncargo switch
    {
        _ when yaEntro => Destino.YaEstaba,
        null or EstadoDeLinea.Cancelado => Destino.Existencias,
        EstadoDeLinea.Tienda or EstadoDeLinea.Entregado => Destino.YaEstaba,
        _ => Destino.Apartado,
    };
}

/// <summary>Lo comprado en un Viaje. Sin ViajeId todavía no hay ninguno.</summary>
public record PorLlegar(Guid? ViajeId, IReadOnlyList<CosaPorLlegar> Cosas)
{
    /// <summary>
    /// Cambia si cambia qué entra, cuánto, de quién, a qué Costo o a dónde va. Quien confirma devuelve la de lo que vio:
    /// así nunca se cierra otra cosa sin que lo sepa.
    /// </summary>
    public string Huella => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(string.Join('\n', Cosas
        .Select(c => string.Create(CultureInfo.InvariantCulture,
            $"{c.Cosa.EncargoId}|{c.Cosa.LineaId}|{c.Cosa.ProductoId}|{c.Cantidad:0.###}|{c.ProveedorId}|{c.Costo:0.##}|{c.Destino}"))
        .Order(StringComparer.Ordinal)))));
}

/// <summary>
/// Una cosa de un Viaje cerrado, con las cifras de ese momento; solo el Costo se completa después. Trae costos: nunca es
/// para el Cajero. ParaLaTienda: entró a Existencias, también si era de un Encargo cancelado.
/// </summary>
public record CosaRecibida(
    Cosa Cosa, string Nombre, bool ParaLaTienda, decimal Cantidad, decimal? Costo, decimal PrecioDeVenta,
    decimal? PrecioAnterior, Referencia? Referencia);

/// <summary>Lo que hay que guardar al llegar un Viaje. La Entrada lleva el id del Viaje: uno no puede hacer dos.</summary>
public record Llegada(
    Entrada? Entrada, IReadOnlyList<Producto> Nuevos, IReadOnlyList<CosaPorLlegar> AExistencias,
    IReadOnlyList<CosaPorLlegar> DeEncargos)
{
    /// <summary>La línea N de la Entrada es la cosa N de AExistencias, desde 1.</summary>
    public static Llegada De(Guid negocioId, PorLlegar viaje, DateOnly fecha, Guid usuarioId)
    {
        var nuevos = new List<Producto>();
        var aExistencias = new List<CosaPorLlegar>();
        foreach (var cosa in viaje.Cosas.Where(c => c.Destino == Destino.Existencias))
        {
            if (cosa.ProductoId is null)
                nuevos.Add(new(negocioId, Guid.NewGuid(), cosa.Nombre, cosa.PrecioDeVenta, PorCompletar: true));
            aExistencias.Add(cosa with { ProductoId = cosa.ProductoId ?? nuevos[^1].Id });
        }
        var entrada = aExistencias.Count == 0
            ? null
            : new Entrada(negocioId, viaje.ViajeId!.Value, fecha, "", "", usuarioId,
                [.. aExistencias.Select(c => new LineaDeEntrada(c.ProductoId!.Value, c.Cantidad, c.Costo, c.ProveedorId))]);
        return new(entrada, nuevos, aExistencias, [.. viaje.Cosas.Where(c => c.Destino != Destino.Existencias)]);
    }
}

public enum ResultadoDeLlegada
{
    Hecho,
    NoExiste,
    NadaEnCamino,
    /// <summary>Lo comprado ya no es lo que se vio. No se guardó nada.</summary>
    Cambio,
    /// <summary>Ya se cerró, con algo distinto de lo que se vio.</summary>
    YaCerrado,
}

/// <summary>
/// Algo que llegó sin que se supiera cuánto costó: una línea de una Entrada, o algo apartado que vino en un Viaje.
/// </summary>
public record SinCosto(
    Guid? EntradaId, int? Numero, Guid? EncargoId, Guid? LineaId, string Nombre, decimal Cantidad, Guid? ProveedorId,
    DateOnly Fecha);

public enum ResultadoDeCosto { Hecho, NoExiste, YaTiene }

public record LlegadaPedida(string Visto, DateOnly Fecha);

public record CostoPedido(decimal Costo);

/// <summary>Reglas de la llegada del Viaje y de completar lo que llegó sin Costo.</summary>
public class Llegadas(Sesion sesion, IRepositorio repositorio)
{
    public async Task Llego(Guid viajeId, LlegadaPedida pedida)
    {
        // En Guatemala el día nunca va adelante del UTC.
        if (pedida.Fecha > DateOnly.FromDateTime(DateTime.UtcNow))
            throw new Rechazo("fecha_futura", StatusCodes.Status400BadRequest);
        var resultado = await repositorio.CerrarViaje(
            sesion.NegocioId, viajeId, pedida.Visto, pedida.Fecha, sesion.Usuario.Id);
        if (resultado == ResultadoDeLlegada.Hecho) return;
        throw resultado switch
        {
            ResultadoDeLlegada.NoExiste => new Rechazo("viaje_desconocido", StatusCodes.Status404NotFound),
            ResultadoDeLlegada.NadaEnCamino => new Rechazo("nada_en_camino"),
            ResultadoDeLlegada.Cambio => new Rechazo("viaje_cambio"),
            ResultadoDeLlegada.YaCerrado => new Rechazo("viaje_ya_cerrado"),
            _ => new InvalidOperationException($"{resultado}"),
        };
    }

    public Task CompletarDeEntrada(Guid entradaId, int numero, decimal costo) =>
        Completar(costo, () => repositorio.CompletarCostoDeEntrada(sesion.NegocioId, entradaId, numero, costo));

    public Task CompletarDeEncargo(Guid encargoId, Guid lineaId, decimal costo) =>
        Completar(costo, () => repositorio.CompletarCostoDeEncargo(sesion.NegocioId, encargoId, lineaId, costo));

    private static async Task Completar(decimal costo, Func<Task<ResultadoDeCosto>> guardar)
    {
        if (!Entradas.CostoSirve(costo)) throw new Rechazo("datos_invalidos", StatusCodes.Status400BadRequest);
        var resultado = await guardar();
        if (resultado == ResultadoDeCosto.Hecho) return;
        throw resultado == ResultadoDeCosto.YaTiene
            ? new Rechazo("ya_tiene_costo")
            : new Rechazo("sin_costo_desconocido", StatusCodes.Status404NotFound);
    }
}

public static class RutasDeLlegadas
{
    /// <summary>Todo es solo del Dueño y pide conexión: nada de esto sube por la cola.</summary>
    public static void MapLlegadas(this RouteGroupBuilder negocio)
    {
        negocio.MapGet("/viaje/por-llegar", async (Sesion sesion, IRepositorio repositorio) =>
        {
            var viaje = await repositorio.PorLlegar(sesion.NegocioId);
            return new
            {
                viaje.ViajeId,
                Visto = viaje.Huella,
                Cosas = viaje.Cosas.Select(c => new
                {
                    c.Cosa.EncargoId,
                    c.ProductoId,
                    c.Nombre,
                    c.Cantidad,
                    c.Costo,
                    c.Destino,
                }),
            };
        }).SoloDueno().Requiere(Funcion.Compras);
        negocio.MapPut("/viajes/{id:guid}/llego", async (Guid id, LlegadaPedida pedida, Llegadas llegadas) =>
        {
            await llegadas.Llego(id, pedida);
            return new { id };
        }).SoloDueno().Requiere(Funcion.Compras);

        // Sin .Requiere: lo que llegó sin Costo se completa aunque después se apague Compras.
        negocio.MapGet("/entradas/sin-costo", async (Sesion sesion, IRepositorio repositorio) =>
        {
            var lineas = await repositorio.SinCosto(sesion.NegocioId);
            var nombres = (await repositorio.Proveedores(sesion.NegocioId)).ToDictionary(p => p.Id, p => p.Nombre);
            return lineas.Select(l => new
            {
                l.EntradaId,
                l.Numero,
                l.EncargoId,
                l.LineaId,
                l.Nombre,
                l.Cantidad,
                DeQuien = l.ProveedorId is { } proveedor ? nombres[proveedor] : "",
                l.Fecha,
            });
        }).SoloDueno();
        negocio.MapPut("/entradas/{id:guid}/lineas/{numero:int}/costo", async (
            Guid id, int numero, CostoPedido pedido, Llegadas llegadas) =>
        {
            await llegadas.CompletarDeEntrada(id, numero, pedido.Costo);
            return pedido;
        }).SoloDueno();
        negocio.MapPut("/encargos/{id:guid}/lineas/{lineaId:guid}/costo", async (
            Guid id, Guid lineaId, CostoPedido pedido, Llegadas llegadas) =>
        {
            await llegadas.CompletarDeEncargo(id, lineaId, pedido.Costo);
            return pedido;
        }).SoloDueno();
    }
}
