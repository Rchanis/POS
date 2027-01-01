namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly Dictionary<(Guid NegocioId, Guid ProductoId), IReadOnlyList<CodigoEnProveedor>> _codigosDeProductos = [];

    public Task<IReadOnlyDictionary<Guid, IReadOnlyList<CodigoEnProveedor>>> CodigosDeProductos(Guid negocioId)
    {
        lock (_candado)
            return Task.FromResult<IReadOnlyDictionary<Guid, IReadOnlyList<CodigoEnProveedor>>>(
                _codigosDeProductos.Where(c => c.Key.NegocioId == negocioId && c.Value.Count > 0)
                    .ToDictionary(c => c.Key.ProductoId, c => c.Value));
    }

    public Task PonerCodigoDeProducto(Guid negocioId, Guid productoId, Guid proveedorId, string? codigo)
    {
        lock (_candado)
        {
            if (codigo is not null) AgregarProveedorDeProducto(negocioId, productoId, proveedorId);
            var llave = (negocioId, productoId);
            _codigosDeProductos[llave] = Con(_codigosDeProductos.GetValueOrDefault(llave, []), proveedorId, codigo);
            return Task.CompletedTask;
        }
    }

    public Task<bool> PonerCodigoDeLinea(Guid negocioId, Guid encargoId, Guid lineaId, Guid proveedorId, string? codigo)
    {
        lock (_candado)
        {
            if (LineaDe(negocioId, Cosa.DeEncargo(encargoId, lineaId)) is not { ProductoId: null } linea)
                return Task.FromResult(false);
            var encargo = _encargos[(negocioId, encargoId)];
            var nueva = linea with { Codigos = Con(linea.Codigos, proveedorId, codigo) };
            _encargos[(negocioId, encargoId)] =
                encargo with { Lineas = [.. encargo.Lineas.Select(l => l.Id == lineaId ? nueva : l)] };
            return Task.FromResult(true);
        }
    }

    /// <summary>Uno corregido queda en su lugar.</summary>
    private static IReadOnlyList<CodigoEnProveedor> Con(
        IReadOnlyList<CodigoEnProveedor> codigos, Guid proveedorId, string? codigo)
    {
        if (codigo is null) return [.. codigos.Where(c => c.ProveedorId != proveedorId)];
        var nuevo = new CodigoEnProveedor(proveedorId, codigo);
        return codigos.Any(c => c.ProveedorId == proveedorId)
            ? [.. codigos.Select(c => c.ProveedorId == proveedorId ? nuevo : c)]
            : [.. codigos, nuevo];
    }
}
