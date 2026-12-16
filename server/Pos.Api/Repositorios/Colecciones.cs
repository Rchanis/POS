namespace Pos.Api.Repositorios;

/// <summary>Algo que se guarda en una colección del Negocio.</summary>
public interface IDocumento
{
    Guid Id { get; }
}

/// <summary>Los documentos que cambiaron desde una marca de sincronización, y la marca nueva.</summary>
public sealed record Cambios<T>(IReadOnlyList<T> Documentos, long Marca);

/// <summary>
/// Una colección de documentos de un Negocio. Cada vez que se guarda un documento recibe una marca nueva y creciente,
/// con la que la Caja baja solo lo que cambió (ticket 04).
/// </summary>
public interface IColeccion<T> where T : class, IDocumento
{
    Task Guardar(Guid negocioId, T documento);
    Task<T?> Obtener(Guid negocioId, Guid id);
    Task<IReadOnlyList<T>> Todos(Guid negocioId);

    /// <summary>Lo guardado después de <paramref name="marca"/>, en orden. Con 0 trae todo.</summary>
    Task<Cambios<T>> CambiosDesde(Guid negocioId, long marca);

    /// <summary>Borra todos los documentos del Negocio (al vencer el plazo de un Negocio sin pago).</summary>
    Task BorrarTodo(Guid negocioId);
}
