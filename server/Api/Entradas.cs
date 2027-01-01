using Pos.Repositorio;

namespace Pos;

/// <summary>
/// La Cantidad disponible de un Producto y su Costo promedio. El Costo se guarda con 4 decimales: es por Unidad base,
/// y al centavo se perdería dinero en lo que cuesta poco. Solo lo ve el Dueño. SinCosto es cuántas entraron con el Costo
/// por completar: no cuentan en el promedio.
/// </summary>
public record Existencias(Guid ProductoId, decimal Cantidad, decimal? Costo, decimal SinCosto = 0)
{
    /// <summary>
    /// Con cero o menos, el Costo de lo que llega reemplaza al anterior. Sin Costo solo sube la Cantidad.
    /// </summary>
    public Existencias Recibir(decimal cantidad, decimal? costo)
    {
        var todas = this with { Cantidad = Cantidad + cantidad, SinCosto = SinCosto + cantidad };
        return costo is null ? todas : todas.Completar(cantidad, costo.Value);
    }

    /// <summary>Sale algo sin cambiar el Costo promedio de lo demás.</summary>
    public Existencias Sacar(decimal cantidad, bool sinCosto) =>
        this with { Cantidad = Cantidad - cantidad, SinCosto = sinCosto ? SinCosto - cantidad : SinCosto };

    /// <summary>
    /// El Costo de una <paramref name="cantidad"/> que ya entró sin él: se promedia con las demás de este momento que sí lo
    /// tienen, y si no hay lo reemplaza.
    /// </summary>
    public Existencias Completar(decimal cantidad, decimal costo)
    {
        var conCosto = Cantidad - SinCosto;
        return this with
        {
            SinCosto = SinCosto - cantidad,
            Costo = conCosto <= 0 || Costo is null
                ? costo
                : decimal.Round((conCosto * Costo.Value + cantidad * costo) / (conCosto + cantidad), 4, MidpointRounding.AwayFromZero),
        };
    }
}

/// <summary>
/// El Costo es por cada uno; nulo mientras esté en "Entradas sin costo". El Proveedor va por línea porque un Viaje compra
/// a varios.
/// </summary>
public record LineaDeEntrada(Guid ProductoId, decimal Cantidad, decimal? Costo, Guid? ProveedorId);

/// <summary>Mercadería que llega y aumenta Existencias. DeQuien es el texto libre de cuando Compras está apagada.</summary>
public record Entrada(Guid NegocioId, Guid Id, DateOnly Fecha, string DeQuien, string Nota, Guid UsuarioId,
    IReadOnlyList<LineaDeEntrada> Lineas);

public record LineaPedida(Guid ProductoId, decimal Cantidad, decimal Costo);

/// <summary>El id nace en el dispositivo: reintentar con el mismo no suma dos veces.</summary>
public record EntradaPedida(Guid Id, DateOnly Fecha, string DeQuien, string Nota, Guid? ProveedorId, LineaPedida[] Lineas);

/// <summary>Reglas de las Entradas de un Negocio.</summary>
public class Entradas(Sesion sesion, IRepositorio repositorio, Funciones funciones, Proveedores proveedores)
{
    private const int Recientes = 50;
    private const decimal Maximo = 1_000_000_000m;

    public Task<IReadOnlyList<Entrada>> Ultimas() => repositorio.Entradas(sesion.NegocioId, Recientes);

    public async Task<Entrada> Registrar(EntradaPedida pedida)
    {
        if (pedida.Lineas.Length == 0 || !pedida.Lineas.All(l => l is not null && Sirve(l.Cantidad, 3) && CostoSirve(l.Costo)))
            throw new Rechazo("entrada_invalida", StatusCodes.Status400BadRequest);
        // Una fecha futura por error dejaría fijo el último precio. En Guatemala el día nunca va adelante del UTC.
        if (pedida.Fecha > DateOnly.FromDateTime(DateTime.UtcNow))
            throw new Rechazo("fecha_futura", StatusCodes.Status400BadRequest);

        var entrada = new Entrada(sesion.NegocioId, pedida.Id, pedida.Fecha, pedida.DeQuien.Trim(), pedida.Nota.Trim(),
            sesion.Usuario.Id,
            [.. pedida.Lineas.Select(l => new LineaDeEntrada(l.ProductoId, l.Cantidad, l.Costo, pedida.ProveedorId))]);

        // Antes que las demás reglas: un reintento vale aunque Compras haya cambiado después de guardarla.
        if (await Guardada(entrada)) return entrada;

        var conCompras = (await funciones.Encendidas(sesion.NegocioId)).Contains(Funcion.Compras);
        if (!conCompras && pedida.ProveedorId is not null) throw new Rechazo("funcion_apagada");
        if (conCompras && entrada.DeQuien != "") throw new Rechazo("elija_proveedor");
        await proveedores.Comprobar(entrada.Lineas.Select(l => l.ProductoId), pedida.ProveedorId);

        if (!await repositorio.RegistrarEntrada(entrada)) await Guardada(entrada); // la repetida llegó a la vez
        return entrada;
    }

    private async Task<bool> Guardada(Entrada entrada)
    {
        if (await repositorio.Entrada(entrada.NegocioId, entrada.Id) is not { } guardada) return false;
        return guardada.Fecha == entrada.Fecha && guardada.DeQuien == entrada.DeQuien && guardada.Nota == entrada.Nota
            && guardada.Lineas.SequenceEqual(entrada.Lineas)
                ? true
                : throw new Rechazo("entrada_ya_guardada");
    }

    public static bool CostoSirve(decimal costo) => Sirve(costo, 2);

    private static bool Sirve(decimal numero, int decimales) =>
        numero is > 0 and < Maximo && decimal.Round(numero, decimales) == numero;
}

public static class RutasDeEntradas
{
    /// <summary>Son de la base: funcionan con Compras apagada. Llevan Costo, por eso son solo del Dueño.</summary>
    public static void MapEntradas(this RouteGroupBuilder negocio)
    {
        negocio.MapGet("/entradas", async (Entradas entradas, Proveedores proveedores) =>
            Ver(await entradas.Ultimas(), await proveedores.Todos())).SoloDueno();
        negocio.MapPost("/entradas", async (EntradaPedida pedida, Entradas entradas, Proveedores proveedores) =>
            Ver([await entradas.Registrar(pedida)], await proveedores.Todos()).Single()).SoloDueno();
        negocio.MapGet("/existencias", (Sesion sesion, IRepositorio repositorio) =>
            repositorio.Existencias(sesion.NegocioId)).SoloDueno();
    }

    /// <summary>De quién viene sale igual haya sido texto libre o Proveedor: es un dato de la Entrada, no de Compras.</summary>
    private static IEnumerable<object> Ver(IEnumerable<Entrada> entradas, IEnumerable<Proveedor> proveedores)
    {
        var nombres = proveedores.ToDictionary(p => p.Id, p => p.Nombre);
        return entradas.Select(e => new
        {
            e.Id,
            e.Fecha,
            DeQuien = e.DeQuien != ""
                ? e.DeQuien
                : string.Join(", ", e.Lineas.Select(l => l.ProveedorId).OfType<Guid>().Distinct().Select(id => nombres[id])),
            e.Nota,
            Lineas = e.Lineas.Select(l => new { l.ProductoId, l.Cantidad, l.Costo }),
        });
    }
}
