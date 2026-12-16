namespace Pos.Api.Repositorios;

/// <summary>Colección en memoria. Guarda copias (por JSON) para comportarse como una base real.</summary>
internal sealed class ColeccionEnMemoria<T>(Func<long> siguienteMarca) : IColeccion<T> where T : class, IDocumento
{
    private readonly Lock _candado = new();
    private readonly Dictionary<Guid, (Guid NegocioId, long Marca, string Datos)> _filas = new();

    public Task Guardar(Guid negocioId, T documento)
    {
        lock (_candado)
        {
            if (_filas.TryGetValue(documento.Id, out var existente) && existente.NegocioId != negocioId)
                return Task.CompletedTask; // Igual que PostgreSQL: un documento ajeno no se toca.
            _filas[documento.Id] = (negocioId, siguienteMarca(), Json.Escribir(documento));
        }
        return Task.CompletedTask;
    }

    public Task<T?> Obtener(Guid negocioId, Guid id)
    {
        lock (_candado)
            return Task.FromResult(_filas.TryGetValue(id, out var fila) && fila.NegocioId == negocioId ? Json.Leer<T>(fila.Datos) : null);
    }

    public Task BorrarTodo(Guid negocioId)
    {
        lock (_candado)
            foreach (var id in _filas.Where(f => f.Value.NegocioId == negocioId).Select(f => f.Key).ToList()) _filas.Remove(id);
        return Task.CompletedTask;
    }

    public Task<IReadOnlyList<T>> Todos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<T>>(_filas.Values.Where(f => f.NegocioId == negocioId)
                .OrderBy(f => f.Marca).Select(f => Json.Leer<T>(f.Datos)).ToList());
    }

    public Task<Cambios<T>> CambiosDesde(Guid negocioId, long marca)
    {
        lock (_candado)
        {
            var filas = _filas.Values.Where(f => f.NegocioId == negocioId && f.Marca > marca).OrderBy(f => f.Marca).ToList();
            return Task.FromResult(new Cambios<T>(filas.Select(f => Json.Leer<T>(f.Datos)).ToList(),
                filas.Count == 0 ? marca : filas[^1].Marca));
        }
    }
}
