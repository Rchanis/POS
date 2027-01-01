using Dapper;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    public async Task CrearProducto(Producto producto)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            """
            insert into producto (negocio_id, id, nombre, precio) values (@NegocioId, @Id, @Nombre, @Precio)
            on conflict do nothing
            """, producto);
    }

    public async Task<IReadOnlyList<Producto>> Productos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var productos = await conexion.QueryAsync<Producto>(
            "select negocio_id, id, nombre, precio from producto where negocio_id = @negocioId", new { negocioId });
        return [.. productos.OrderBy(p => p.Nombre, StringComparer.Ordinal)];
    }
}
