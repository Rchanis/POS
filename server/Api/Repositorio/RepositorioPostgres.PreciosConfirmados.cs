using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeConfirmado(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, Guid ProveedorId, decimal Precio, DateTime ConfirmadoEn,
        Guid UsuarioId, DateTime? Hasta);

    public async Task<bool> ConfirmarPrecio(Guid negocioId, PrecioConfirmado confirmado)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteAsync(
            """
            insert into precio_confirmado (negocio_id, encargo_id, linea_id, producto_id, proveedor_id, precio, confirmado_en,
              usuario_id)
            select @negocioId, @EncargoId, @LineaId, @ProductoId, @ProveedorId, @Precio, @En, @UsuarioId
            where exists (select 1 from producto where negocio_id = @negocioId and id = @ProductoId)
              or exists (select 1 from encargo_linea where negocio_id = @negocioId and encargo_id = @EncargoId
                and id = @LineaId and producto_id is null)
            """,
            new
            {
                negocioId,
                confirmado.Cosa.EncargoId,
                confirmado.Cosa.LineaId,
                confirmado.Cosa.ProductoId,
                confirmado.ProveedorId,
                confirmado.Precio,
                confirmado.En,
                confirmado.UsuarioId,
            }) > 0;
    }

    public async Task<IReadOnlyList<PrecioConfirmado>> PreciosConfirmados(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await LeerConfirmados(conexion, null, negocioId);
    }

    private static async Task<IReadOnlyList<PrecioConfirmado>> LeerConfirmados(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId)
    {
        var filas = await conexion.QueryAsync<FilaDeConfirmado>(
            """
            with pagado as (
              select coalesce(v.producto_id, l.producto_id) as producto_id, v.encargo_id, v.linea_id,
                v.proveedor_comprado_id as proveedor_id, v.comprado_en
              from viaje_linea v
              join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is not null
              left join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
              where v.negocio_id = @negocioId and v.estado = 'Comprado' and v.precio is not null
            )
            select c.encargo_id, c.linea_id, c.producto_id, c.proveedor_id, c.precio, c.confirmado_en, c.usuario_id,
              least(c.hasta, (
                select min(p.comprado_en) from pagado p
                where p.proveedor_id = c.proveedor_id and p.comprado_en >= c.confirmado_en
                  and (p.producto_id = c.producto_id or (p.encargo_id = c.encargo_id and p.linea_id = c.linea_id)))) as hasta
            from precio_confirmado c where c.negocio_id = @negocioId order by c.numero
            """, new { negocioId }, transaccion);
        return
        [
            .. filas.Select(f => new PrecioConfirmado(
                new(f.EncargoId, f.LineaId, f.ProductoId), f.ProveedorId, f.Precio, f.ConfirmadoEn, f.UsuarioId, f.Hasta)),
        ];
    }

    /// <summary>La Entrada registró lo pagado: lo confirmado antes deja de usarse.</summary>
    private static Task DejarDeUsar(NpgsqlConnection conexion, NpgsqlTransaction transaccion, Entrada entrada) =>
        conexion.ExecuteAsync(
            """
            update precio_confirmado set hasta = @ahora
            where negocio_id = @NegocioId and producto_id = @ProductoId and proveedor_id = @ProveedorId
              and hasta is null and confirmado_en < @antesDe
            """,
            entrada.Lineas.Where(l => l.Costo is not null && l.ProveedorId is not null).Select(l => new
            {
                entrada.NegocioId,
                l.ProductoId,
                l.ProveedorId,
                ahora = DateTime.UtcNow,
                antesDe = PrecioConfirmado.FinDe(entrada.Fecha),
            }), transaccion);
}
