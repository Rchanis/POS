namespace Pos.Repositorio;

/// <summary>Versión en memoria, para pruebas y para probar sin base. Cada método toma el candado completo.</summary>
public partial class RepositorioEnMemoria : IRepositorio
{
    private readonly Lock _candado = new();
    private readonly Dictionary<Guid, Negocio> _negocios = [];
    private readonly List<Usuario> _usuarios = [];
    private readonly HashSet<(Guid NegocioId, Funcion Funcion)> _funciones = [];

    public Task CrearNegocio(Negocio negocio, IReadOnlyList<Usuario> usuarios)
    {
        lock (_candado)
        {
            if (_negocios.TryAdd(negocio.Id, negocio)) _usuarios.AddRange(usuarios);
            return Task.CompletedTask;
        }
    }

    public Task<Negocio?> Negocio(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(_negocios.GetValueOrDefault(negocioId));
    }

    public Task<Usuario?> Usuario(Guid negocioId, Guid usuarioId)
    {
        lock (_candado)
            return Task.FromResult(_usuarios.Find(u => u.NegocioId == negocioId && u.Id == usuarioId));
    }

    public Task<IReadOnlyList<Usuario>> Usuarios()
    {
        lock (_candado) return Task.FromResult<IReadOnlyList<Usuario>>([.. _usuarios.OrderBy(u => u.Nombre, StringComparer.Ordinal)]);
    }

    public Task<IReadOnlyList<Funcion>> Funciones(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyList<Funcion>>(
                [.. _funciones.Where(f => f.NegocioId == negocioId).Select(f => f.Funcion).Order()]);
    }

    public Task<bool> GuardarFuncion(Guid negocioId, Funcion funcion, bool encendida)
    {
        lock (_candado)
        {
            if (!encendida && funcion == Funcion.Encargos && ContarAbiertos(negocioId) > 0) return Task.FromResult(false);
            if (!encendida && funcion == Funcion.Compras && ContarCompradas(negocioId) > 0) return Task.FromResult(false);
            if (encendida) _funciones.Add((negocioId, funcion));
            else _funciones.Remove((negocioId, funcion));
            return Task.FromResult(true);
        }
    }
}
