using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    public async Task GuardarProveedor(Proveedor proveedor)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            """
            insert into proveedor (negocio_id, id, nombre, telefono, nota, busqueda)
            values (@NegocioId, @Id, @Nombre, @Telefono, @Nota, nullif(@Busqueda, ''))
            on conflict (negocio_id, id) do update
            set nombre = excluded.nombre, telefono = excluded.telefono, nota = excluded.nota,
              busqueda = nullif(coalesce(@Busqueda, proveedor.busqueda), '')
            """, proveedor);
    }

    public async Task<IReadOnlyList<Proveedor>> Proveedores(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var proveedores = await conexion.QueryAsync<Proveedor>(
            "select negocio_id, id, nombre, telefono, nota, busqueda from proveedor where negocio_id = @negocioId",
            new { negocioId });
        return [.. proveedores.OrderBy(p => p.Nombre, StringComparer.Ordinal)];
    }

    public async Task<IReadOnlyList<ProveedorDeProducto>> ProveedoresDeProductos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. await conexion.QueryAsync<ProveedorDeProducto>(
            """
            select p.producto_id, p.proveedor_id, p.proveedor_id = h.proveedor_id as habitual,
                   p.ultimo_precio, p.ultimo_precio_fecha
            from producto_proveedor p
            join proveedor_habitual h on h.negocio_id = p.negocio_id and h.producto_id = p.producto_id
            where p.negocio_id = @negocioId
            """, new { negocioId })];
    }

    public async Task AgregarProveedorDeProducto(Guid negocioId, Guid productoId, Guid proveedorId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await BloquearInventario(conexion, transaccion, negocioId);
        await AgregarProveedor(conexion, transaccion, negocioId, productoId, proveedorId);
        await transaccion.CommitAsync();
    }

    public async Task PonerProveedorHabitual(Guid negocioId, Guid productoId, Guid proveedorId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await BloquearInventario(conexion, transaccion, negocioId);
        await AgregarProveedor(conexion, transaccion, negocioId, productoId, proveedorId);
        await conexion.ExecuteAsync(
            """
            update proveedor_habitual set proveedor_id = @proveedorId
            where negocio_id = @negocioId and producto_id = @productoId
            """, new { negocioId, productoId, proveedorId }, transaccion);
        await transaccion.CommitAsync();
    }

    private static Task AgregarProveedor(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid productoId, Guid proveedorId) => conexion.ExecuteAsync(
        """
        insert into producto_proveedor (negocio_id, producto_id, proveedor_id)
        values (@negocioId, @productoId, @proveedorId) on conflict do nothing;
        insert into proveedor_habitual (negocio_id, producto_id, proveedor_id)
        values (@negocioId, @productoId, @proveedorId) on conflict do nothing
        """, new { negocioId, productoId, proveedorId }, transaccion);
}
