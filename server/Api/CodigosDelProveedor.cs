using Pos.Repositorio;

namespace Pos;

/// <summary>El código con que un Proveedor conoce algo. Es texto tal cual, con sus ceros al inicio.</summary>
public record CodigoEnProveedor(Guid ProveedorId, string Codigo)
{
    private const int Largo = 50;

    /// <summary>Solo le quita los espacios de las orillas.</summary>
    public static string Revisar(string codigo)
    {
        codigo = codigo.Trim();
        return codigo.Length is > 0 and <= Largo && !codigo.Any(char.IsControl)
            ? codigo
            : throw new Rechazo("datos_invalidos", StatusCodes.Status400BadRequest);
    }
}

/// <summary>Nulo lo quita.</summary>
public record NuevoCodigo(string? Codigo);

/// <summary>Reglas de los Códigos del proveedor.</summary>
public class CodigosDelProveedor(Sesion sesion, IRepositorio repositorio, Proveedores proveedores)
{
    public async Task PonerEnProducto(Guid productoId, Guid proveedorId, string? codigo)
    {
        codigo = codigo is null ? null : CodigoEnProveedor.Revisar(codigo);
        await proveedores.Comprobar([productoId], proveedorId);
        await repositorio.PonerCodigoDeProducto(sesion.NegocioId, productoId, proveedorId, codigo);
    }

    public async Task PonerEnLinea(Guid encargoId, Guid lineaId, Guid proveedorId, string? codigo)
    {
        codigo = codigo is null ? null : CodigoEnProveedor.Revisar(codigo);
        await proveedores.Comprobar([], proveedorId);
        if (!await repositorio.PonerCodigoDeLinea(sesion.NegocioId, encargoId, lineaId, proveedorId, codigo))
            throw new Rechazo("linea_desconocida");
    }

    /// <summary>Los de una línea al anotarla. Sirven aunque la Función esté apagada: se guardan y no se enseñan.</summary>
    public async Task<IReadOnlyList<CodigoEnProveedor>> AlAnotar(DatosDeLinea linea)
    {
        if (linea.Codigos is not { Count: > 0 } codigos) return [];
        if (sesion.Usuario.Rol != Rol.Dueno) throw new Rechazo("solo_dueno", StatusCodes.Status403Forbidden);
        if (linea.ProductoId is not null || codigos.Any(c => c is null)
            || codigos.DistinctBy(c => c.ProveedorId).Count() != codigos.Count)
            throw new Rechazo("datos_invalidos", StatusCodes.Status400BadRequest);
        foreach (var codigo in codigos) await proveedores.Comprobar([], codigo.ProveedorId);
        return [.. codigos.Select(c => c with { Codigo = CodigoEnProveedor.Revisar(c.Codigo) })];
    }

    /// <summary>Toda respuesta con códigos pregunta aquí: solo el Dueño, y con la Función encendida.</summary>
    public static async Task<bool> SeVen(Sesion sesion, IRepositorio repositorio) =>
        sesion.Usuario.Rol == Rol.Dueno
        && (await new Funciones(repositorio, []).Encendidas(sesion.NegocioId)).Contains(Funcion.CodigosDelProveedor);
}

public static class RutasDeCodigos
{
    public static void MapCodigosDelProveedor(this RouteGroupBuilder negocio)
    {
        negocio.MapPut("/productos/{productoId:guid}/codigos/{proveedorId:guid}", async (
            Guid productoId, Guid proveedorId, NuevoCodigo nuevo, CodigosDelProveedor codigos) =>
        {
            await codigos.PonerEnProducto(productoId, proveedorId, nuevo.Codigo);
            return nuevo;
        }).SoloDueno().Requiere(Funcion.CodigosDelProveedor);
        negocio.MapPut("/encargos/{id:guid}/lineas/{lineaId:guid}/codigos/{proveedorId:guid}", async (
            Guid id, Guid lineaId, Guid proveedorId, NuevoCodigo nuevo, CodigosDelProveedor codigos, Sesion sesion,
            IRepositorio repositorio) =>
        {
            await codigos.PonerEnLinea(id, lineaId, proveedorId, nuevo.Codigo);
            return await RutasDeEncargos.Uno(id, sesion, repositorio);
        }).SoloDueno().Requiere(Funcion.CodigosDelProveedor);
    }
}
