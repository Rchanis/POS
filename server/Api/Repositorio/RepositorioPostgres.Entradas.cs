using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeEntrada(Guid Id, DateOnly Fecha, string DeQuien, string Nota, Guid UsuarioId);
    private record FilaDeLinea(Guid EntradaId, Guid ProductoId, decimal Cantidad, decimal Costo, Guid? ProveedorId);

    public async Task<bool> RegistrarEntrada(Entrada entrada)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // Si la misma Entrada se está guardando a la vez, aquí espera a que la otra termine.
        var nuevas = await conexion.ExecuteAsync(
            """
            insert into entrada (negocio_id, id, fecha, de_quien, nota, usuario_id)
            values (@NegocioId, @Id, @Fecha, @DeQuien, @Nota, @UsuarioId) on conflict (negocio_id, id) do nothing
            """, entrada, transaccion);
        if (nuevas == 0) return false;

        await conexion.ExecuteAsync(
            """
            insert into entrada_linea (negocio_id, entrada_id, numero, producto_id, cantidad, costo, proveedor_id)
            values (@NegocioId, @EntradaId, @Numero, @ProductoId, @Cantidad, @Costo, @ProveedorId)
            """,
            entrada.Lineas.Index().Select(l => new
            {
                entrada.NegocioId,
                EntradaId = entrada.Id,
                Numero = l.Index + 1,
                l.Item.ProductoId,
                l.Item.Cantidad,
                l.Item.Costo,
                l.Item.ProveedorId,
            }), transaccion);

        // Producto por producto y siempre en el mismo orden, para que dos Entradas a la vez no se traben entre sí.
        foreach (var lineas in entrada.Lineas.GroupBy(l => l.ProductoId).OrderBy(g => g.Key))
            await Recibir(conexion, transaccion, entrada, lineas.Key, [.. lineas]);
        await transaccion.CommitAsync();
        return true;
    }

    private static async Task Recibir(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Entrada entrada, Guid productoId, IReadOnlyList<LineaDeEntrada> lineas)
    {
        var llave = new { entrada.NegocioId, productoId };
        await conexion.ExecuteAsync(
            """
            insert into existencias (negocio_id, producto_id, cantidad) values (@NegocioId, @productoId, 0)
            on conflict do nothing
            """, llave, transaccion);
        var existencias = await conexion.QuerySingleAsync<Existencias>(
            """
            select producto_id, cantidad, costo from existencias
            where negocio_id = @NegocioId and producto_id = @productoId for update
            """, llave, transaccion);
        existencias = lineas.Aggregate(existencias, (e, l) => e.Recibir(l.Cantidad, l.Costo));
        await conexion.ExecuteAsync(
            """
            update existencias set cantidad = @Cantidad, costo = @Costo
            where negocio_id = @NegocioId and producto_id = @ProductoId
            """, new { entrada.NegocioId, productoId, existencias.Cantidad, existencias.Costo }, transaccion);

        foreach (var linea in lineas)
        {
            if (linea.ProveedorId is not { } proveedorId) continue;
            await AgregarProveedor(conexion, transaccion, entrada.NegocioId, productoId, proveedorId);
            await conexion.ExecuteAsync(
                """
                update producto_proveedor set ultimo_precio = @Costo, ultimo_precio_fecha = @Fecha
                where negocio_id = @NegocioId and producto_id = @productoId and proveedor_id = @proveedorId
                  and (ultimo_precio_fecha is null or ultimo_precio_fecha <= @Fecha)
                """, new { entrada.NegocioId, productoId, proveedorId, linea.Costo, entrada.Fecha }, transaccion);
        }
    }

    public async Task<Entrada?> Entrada(Guid negocioId, Guid entradaId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return (await LeerEntradas(conexion, negocioId,
            "select id, fecha, de_quien, nota, usuario_id from entrada where negocio_id = @negocioId and id = @entradaId",
            new { negocioId, entradaId })).SingleOrDefault();
    }

    public async Task<IReadOnlyList<Entrada>> Entradas(Guid negocioId, int cuantas)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await LeerEntradas(conexion, negocioId,
            """
            select id, fecha, de_quien, nota, usuario_id from entrada where negocio_id = @negocioId
            order by fecha desc, orden desc fetch first @cuantas rows only
            """, new { negocioId, cuantas });
    }

    private static async Task<IReadOnlyList<Entrada>> LeerEntradas(
        NpgsqlConnection conexion, Guid negocioId, string consulta, object datos)
    {
        // Una Entrada no cambia después de guardada: las dos consultas no necesitan ir en una transacción.
        var entradas = (await conexion.QueryAsync<FilaDeEntrada>(consulta, datos)).AsList();
        var lineas = (await conexion.QueryAsync<FilaDeLinea>(
            """
            select entrada_id, producto_id, cantidad, costo, proveedor_id from entrada_linea
            where negocio_id = @negocioId and entrada_id = any(@ids) order by entrada_id, numero
            """, new { negocioId, ids = entradas.Select(e => e.Id).ToArray() })).ToLookup(l => l.EntradaId);
        return [.. entradas.Select(e => new Entrada(negocioId, e.Id, e.Fecha, e.DeQuien, e.Nota, e.UsuarioId,
            [.. lineas[e.Id].Select(l => new LineaDeEntrada(l.ProductoId, l.Cantidad, l.Costo, l.ProveedorId))]))];
    }

    public async Task<IReadOnlyList<Existencias>> Existencias(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. await conexion.QueryAsync<Existencias>(
            "select producto_id, cantidad, costo from existencias where negocio_id = @negocioId", new { negocioId })];
    }
}
