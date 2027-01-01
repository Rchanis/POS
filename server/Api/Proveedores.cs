using Pos.Repositorio;

namespace Pos;

/// <summary>
/// A quien el Negocio le compra. Una empresa a la que se le compra de dos formas son dos Proveedores. Busqueda es la
/// dirección para buscar un código en su página (ver <see cref="Pos.Busqueda"/>); nula si no tiene.
/// </summary>
public record Proveedor(Guid NegocioId, Guid Id, string Nombre, string Telefono, string Nota, string? Busqueda = null);

/// <summary>
/// Un Proveedor de un Producto. Mientras el Producto tenga alguno, exactamente uno es el habitual.
/// El último precio es el de la Entrada con la fecha más nueva; nulo si todavía no le ha comprado.
/// </summary>
public record ProveedorDeProducto(
    Guid ProductoId, Guid ProveedorId, bool Habitual, decimal? UltimoPrecio, DateOnly? UltimoPrecioFecha);

/// <summary>Sin Busqueda queda la que tenía; vacía la quita.</summary>
public record DatosDeProveedor(string Nombre, string Telefono, string Nota, string? Busqueda = null);

public record EleccionDeProveedor(Guid ProveedorId);

/// <summary>Reglas de los Proveedores de un Negocio.</summary>
public class Proveedores(Sesion sesion, IRepositorio repositorio)
{
    public Task<IReadOnlyList<Proveedor>> Todos() => repositorio.Proveedores(sesion.NegocioId);

    public Task<IReadOnlyList<ProveedorDeProducto>> DeProductos() => repositorio.ProveedoresDeProductos(sesion.NegocioId);

    public async Task<IReadOnlyList<Proveedor>> Guardar(Guid id, DatosDeProveedor datos)
    {
        var nombre = datos.Nombre.Trim();
        if (nombre == "") throw new Rechazo("falta_nombre", StatusCodes.Status400BadRequest);
        if (datos.Busqueda is not null && !await CodigosDelProveedor.SeVen(sesion, repositorio))
            throw new Rechazo("funcion_apagada");
        await repositorio.GuardarProveedor(new(
            sesion.NegocioId, id, nombre, datos.Telefono.Trim(), datos.Nota.Trim(), Busqueda.Revisar(datos.Busqueda)));
        return await Todos();
    }

    public async Task<IReadOnlyList<ProveedorDeProducto>> Agregar(Guid productoId, Guid proveedorId)
    {
        await Comprobar([productoId], proveedorId);
        await repositorio.AgregarProveedorDeProducto(sesion.NegocioId, productoId, proveedorId);
        return await DeProductos();
    }

    public async Task<IReadOnlyList<ProveedorDeProducto>> PonerHabitual(Guid productoId, Guid proveedorId)
    {
        await Comprobar([productoId], proveedorId);
        await repositorio.PonerProveedorHabitual(sesion.NegocioId, productoId, proveedorId);
        return await DeProductos();
    }

    /// <summary>Todo lo que se nombra es de este Negocio.</summary>
    public async Task Comprobar(IEnumerable<Guid> productos, Guid? proveedorId)
    {
        var suyos = (await repositorio.Productos(sesion.NegocioId)).Select(p => p.Id).ToHashSet();
        if (!productos.All(suyos.Contains)) throw new Rechazo("producto_desconocido", StatusCodes.Status404NotFound);
        if (proveedorId is not null && (await Todos()).All(p => p.Id != proveedorId))
            throw new Rechazo("proveedor_desconocido", StatusCodes.Status404NotFound);
    }
}

public static class RutasDeProveedores
{
    public static void MapProveedores(this RouteGroupBuilder negocio)
    {
        // Los precios de compra solo salen por rutas de Dueño.
        static void Proteger(RouteHandlerBuilder ruta) => ruta.SoloDueno().Requiere(Funcion.Compras);

        Proteger(negocio.MapGet("/proveedores", async (Proveedores proveedores, Sesion sesion, IRepositorio repositorio) =>
            await Ver(await proveedores.Todos(), sesion, repositorio)));
        Proteger(negocio.MapPut("/proveedores/{id:guid}", async (
                Guid id, DatosDeProveedor datos, Proveedores proveedores, Sesion sesion, IRepositorio repositorio) =>
            await Ver(await proveedores.Guardar(id, datos), sesion, repositorio)));
        Proteger(negocio.MapGet("/productos/proveedores", (Proveedores proveedores) => proveedores.DeProductos()));
        Proteger(negocio.MapPut("/productos/{productoId:guid}/proveedores/{proveedorId:guid}",
            (Guid productoId, Guid proveedorId, Proveedores proveedores) => proveedores.Agregar(productoId, proveedorId)));
        Proteger(negocio.MapPut("/productos/{productoId:guid}/proveedor-habitual",
            (Guid productoId, EleccionDeProveedor eleccion, Proveedores proveedores) =>
                proveedores.PonerHabitual(productoId, eleccion.ProveedorId)));
    }

    private static async Task<IEnumerable<object>> Ver(
        IEnumerable<Proveedor> proveedores, Sesion sesion, IRepositorio repositorio)
    {
        var conBusqueda = await CodigosDelProveedor.SeVen(sesion, repositorio);
        return proveedores.Select(p => Ver(p, conBusqueda));
    }

    /// <summary>La dirección de búsqueda es de los Códigos del proveedor: apagados no sale.</summary>
    internal static object Ver(Proveedor p, bool conBusqueda) =>
        new { p.Id, p.Nombre, p.Telefono, p.Nota, Busqueda = conBusqueda ? p.Busqueda : null };
}
