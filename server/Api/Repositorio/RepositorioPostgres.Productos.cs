using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    public async Task CrearProducto(Producto producto)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await CrearProducto(conexion, null, producto);
    }

    private static Task CrearProducto(NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Producto producto) =>
        conexion.ExecuteAsync(
            """
            insert into producto (negocio_id, id, nombre, precio, por_completar)
            values (@NegocioId, @Id, @Nombre, @Precio, @PorCompletar)
            on conflict do nothing
            """, producto, transaccion);

    public async Task<IReadOnlyList<Producto>> Productos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var productos = await conexion.QueryAsync<Producto>(
            "select negocio_id, id, nombre, precio, por_completar from producto where negocio_id = @negocioId", new { negocioId });
        return [.. productos.OrderBy(p => p.Nombre, StringComparer.Ordinal)];
    }
}
