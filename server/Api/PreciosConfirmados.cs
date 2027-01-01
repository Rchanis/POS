using System.Text.RegularExpressions;
using Pos.Repositorio;

namespace Pos;

/// <summary>
/// Lo que alguien vio que cuesta algo con un Proveedor, sin comprarlo todavía. No cambia el Costo ni el último precio.
/// Hasta es cuando se registró un precio pagado en ese Proveedor: desde ahí ya no se usa. Solo cuenta lo que ya no se
/// puede deshacer, una Entrada o un Viaje que llegó; lo comprado en el Viaje abierto lo mira la app.
/// </summary>
public record PrecioConfirmado(
    Cosa Cosa, Guid ProveedorId, decimal Precio, DateTime En, Guid UsuarioId, DateTime? Hasta = null)
{
    /// <summary>
    /// Con cuál se compara algo comprado: el último de antes de la compra que todavía se usaba. Los casos están en
    /// ejemplos/precio-confirmado.json; en la app es alComprar (precio_confirmado.dart).
    /// </summary>
    public static decimal? AlComprar(
        IEnumerable<PrecioConfirmado> confirmados, Cosa cosa, Guid? proveedorId, DateTime? compradoEn) => confirmados
        .LastOrDefault(c => c.Cosa == cosa && c.ProveedorId == proveedorId && c.En <= compradoEn && !(c.Hasta <= compradoEn))
        ?.Precio;

    /// <summary>
    /// Una Entrada solo trae el día: cuenta como pagado después de todo lo confirmado ese día o antes. Guatemala es UTC−6
    /// todo el año.
    /// </summary>
    public static DateTime FinDe(DateOnly dia) => dia.AddDays(1).ToDateTime(new(6, 0), DateTimeKind.Utc);
}

public record NuevoPrecioConfirmado(decimal Precio);

/// <summary>
/// La dirección donde la persona busca un código en la página de un Proveedor. El sistema solo la abre en el navegador:
/// nunca la consulta. Los casos están en ejemplos/busqueda.json; en la app es busquedaValida (precio_confirmado.dart).
/// </summary>
public static partial class Busqueda
{
    /// <summary>Solo https, sin usuario, y con {codigo} después del servidor. Un "%" pegado cambiaría el código.</summary>
    [GeneratedRegex(@"^[Hh][Tt][Tt][Pp][Ss]://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?[/?][^\s\\\x00-\x1f\x7f]*(?<!%.?)\{codigo\}[^\s\\\x00-\x1f\x7f]*\z")]
    private static partial Regex Forma();

    /// <summary>Nulo: no se dijo nada, queda la que tenía. Vacía: se quita.</summary>
    public static string? Revisar(string? direccion) =>
        direccion?.Trim() is not { Length: > 0 } texto ? direccion?.Trim()
        : texto.Length <= 500 && Forma().IsMatch(texto) ? texto
        : throw new Rechazo("busqueda_invalida", StatusCodes.Status400BadRequest);
}

/// <summary>Reglas de Confirmar un precio. Es parte de los Códigos del proveedor.</summary>
public class PreciosConfirmados(Sesion sesion, IRepositorio repositorio, Proveedores proveedores)
{
    public async Task<PrecioConfirmado> Confirmar(Cosa cosa, Guid proveedorId, decimal precio)
    {
        Encargos.ExigirPrecio(precio);
        await proveedores.Comprobar(cosa.ProductoId is { } producto ? [producto] : [], proveedorId);
        var confirmado = new PrecioConfirmado(cosa, proveedorId, precio, DateTime.UtcNow, sesion.Usuario.Id);
        return await repositorio.ConfirmarPrecio(sesion.NegocioId, confirmado)
            ? confirmado
            : throw new Rechazo("linea_desconocida");
    }

    /// <summary>Los que todavía sirven para comparar: con lo que se compre, o con lo ya comprado en el Viaje abierto.</summary>
    public static async Task<IEnumerable<PrecioConfirmado>> QueSirven(
        IRepositorio repositorio, Guid negocioId, IReadOnlyList<LineaDelViaje> delViaje) =>
        (await repositorio.PreciosConfirmados(negocioId))
        .Where(c => c.Hasta is null || delViaje.Any(l => l.CompradoEn < c.Hasta));
}

public static class RutasDePreciosConfirmados
{
    /// <summary>Piden conexión: nada de esto sube por la cola.</summary>
    public static void MapPreciosConfirmados(this RouteGroupBuilder negocio)
    {
        negocio.MapPost("/productos/{productoId:guid}/precios-confirmados/{proveedorId:guid}", async (
                Guid productoId, Guid proveedorId, NuevoPrecioConfirmado nuevo, PreciosConfirmados precios) =>
            Ver(await precios.Confirmar(Cosa.DeLaTienda(productoId), proveedorId, nuevo.Precio)))
            .SoloDueno().Requiere(Funcion.CodigosDelProveedor);
        negocio.MapPost("/encargos/{id:guid}/lineas/{lineaId:guid}/precios-confirmados/{proveedorId:guid}", async (
                Guid id, Guid lineaId, Guid proveedorId, NuevoPrecioConfirmado nuevo, PreciosConfirmados precios) =>
            Ver(await precios.Confirmar(Cosa.DeEncargo(id, lineaId), proveedorId, nuevo.Precio)))
            .SoloDueno().Requiere(Funcion.CodigosDelProveedor);
    }

    internal static object Ver(PrecioConfirmado c) => new
    {
        c.Cosa.EncargoId,
        c.Cosa.LineaId,
        c.Cosa.ProductoId,
        c.ProveedorId,
        c.Precio,
        c.En,
        c.Hasta,
    };
}
