using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeCodigoDeProducto(Guid ProductoId, Guid ProveedorId, string Codigo);
    private record FilaDeCodigoDeLinea(Guid EncargoId, Guid LineaId, Guid ProveedorId, string Codigo);

    public async Task<IReadOnlyDictionary<Guid, IReadOnlyList<CodigoEnProveedor>>> CodigosDeProductos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return (await conexion.QueryAsync<FilaDeCodigoDeProducto>(
                "select producto_id, proveedor_id, codigo from codigo_de_producto where negocio_id = @negocioId",
                new { negocioId }))
            .GroupBy(c => c.ProductoId)
            .ToDictionary(g => g.Key, IReadOnlyList<CodigoEnProveedor> (g) =>
                [.. g.Select(c => new CodigoEnProveedor(c.ProveedorId, c.Codigo))]);
    }

    public async Task PonerCodigoDeProducto(Guid negocioId, Guid productoId, Guid proveedorId, string? codigo)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var datos = new { negocioId, productoId, proveedorId, codigo };
        if (codigo is null)
        {
            await conexion.ExecuteAsync(
                """
                delete from codigo_de_producto
                where negocio_id = @negocioId and producto_id = @productoId and proveedor_id = @proveedorId
                """, datos, transaccion);
        }
        else
        {
            await AgregarProveedor(conexion, transaccion, negocioId, productoId, proveedorId);
            await conexion.ExecuteAsync(
                """
                insert into codigo_de_producto (negocio_id, producto_id, proveedor_id, codigo)
                values (@negocioId, @productoId, @proveedorId, @codigo)
                on conflict (negocio_id, producto_id, proveedor_id) do update set codigo = excluded.codigo
                """, datos, transaccion);
        }
        await transaccion.CommitAsync();
    }

    public async Task<bool> PonerCodigoDeLinea(
        Guid negocioId, Guid encargoId, Guid lineaId, Guid proveedorId, string? codigo)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var datos = new { negocioId, encargoId, lineaId, proveedorId };
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @negocioId and id = @encargoId for update", datos, transaccion);
        if (!await conexion.ExecuteScalarAsync<bool>(
                """
                select exists (select 1 from encargo_linea
                  where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId and producto_id is null)
                """, datos, transaccion)) return false;
        if (codigo is null)
            await conexion.ExecuteAsync(
                """
                delete from codigo_de_linea where negocio_id = @negocioId and encargo_id = @encargoId
                  and linea_id = @lineaId and proveedor_id = @proveedorId
                """, datos, transaccion);
        else
            await GuardarCodigosDeLineas(
                conexion, transaccion, negocioId, [new(encargoId, lineaId, proveedorId, codigo)]);
        await transaccion.CommitAsync();
        return true;
    }

    private static Task GuardarCodigosDeLineas(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, IEnumerable<FilaDeCodigoDeLinea> codigos) => conexion.ExecuteAsync(
        """
        insert into codigo_de_linea (negocio_id, encargo_id, linea_id, proveedor_id, codigo)
        values (@negocioId, @EncargoId, @LineaId, @ProveedorId, @Codigo)
        on conflict (negocio_id, encargo_id, linea_id, proveedor_id) do update set codigo = excluded.codigo
        """, codigos.Select(c => new { negocioId, c.EncargoId, c.LineaId, c.ProveedorId, c.Codigo }), transaccion);

    private static async Task<ILookup<(Guid EncargoId, Guid LineaId), CodigoEnProveedor>> LeerCodigosDeLineas(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId) =>
        (await conexion.QueryAsync<FilaDeCodigoDeLinea>(
            """
            select encargo_id, linea_id, proveedor_id, codigo from codigo_de_linea
            where negocio_id = @negocioId and (@encargoId::uuid is null or encargo_id = @encargoId) order by numero
            """, new { negocioId, encargoId }, transaccion))
        .ToLookup(c => (c.EncargoId, c.LineaId), c => new CodigoEnProveedor(c.ProveedorId, c.Codigo));
}
