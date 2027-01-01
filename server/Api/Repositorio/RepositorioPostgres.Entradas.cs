using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeEntrada(Guid Id, DateOnly Fecha, string DeQuien, string Nota, Guid UsuarioId);
    private record FilaDeLinea(Guid EntradaId, Guid ProductoId, decimal Cantidad, decimal? Costo, Guid? ProveedorId);

    public async Task<bool> RegistrarEntrada(Entrada entrada)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await BloquearInventario(conexion, transaccion, entrada.NegocioId);
        if (!await RegistrarEntrada(conexion, transaccion, entrada)) return false;
        // La de un Viaje no pasa por aquí: ahí cada cosa dejó de usarlo cuando se compró (ver LeerConfirmados).
        await DejarDeUsar(conexion, transaccion, entrada);
        await transaccion.CommitAsync();
        return true;
    }

    /// <summary>
    /// De uno en uno por Negocio todo lo que mueve Existencias, Costos y últimos precios, para que dos cambios a la vez no
    /// se traben entre sí. Va antes que cualquier otro bloqueo.
    /// </summary>
    private static Task BloquearInventario(NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId) =>
        conexion.ExecuteAsync("select 1 from negocio where id = @negocioId for no key update", new { negocioId }, transaccion);

    /// <summary>Después de BloquearInventario. Falso: el id ya existe.</summary>
    private static async Task<bool> RegistrarEntrada(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Entrada entrada)
    {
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

        foreach (var linea in entrada.Lineas)
        {
            await CambiarExistencias(conexion, transaccion, entrada.NegocioId, linea.ProductoId,
                e => e.Recibir(linea.Cantidad, linea.Costo));
            await RecordarPrecio(conexion, transaccion, entrada.NegocioId, linea.ProductoId, linea.ProveedorId,
                linea.Costo, entrada.Fecha);
        }
        return true;
    }

    private static async Task CambiarExistencias(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid productoId, Func<Existencias, Existencias> cambio)
    {
        var llave = new { negocioId, productoId };
        await conexion.ExecuteAsync(
            """
            insert into existencias (negocio_id, producto_id, cantidad) values (@negocioId, @productoId, 0)
            on conflict do nothing
            """, llave, transaccion);
        var existencias = await conexion.QuerySingleAsync<Existencias>(
            """
            select producto_id, cantidad, costo, sin_costo from existencias
            where negocio_id = @negocioId and producto_id = @productoId for update
            """, llave, transaccion);
        existencias = cambio(existencias);
        await conexion.ExecuteAsync(
            """
            update existencias set cantidad = @Cantidad, costo = @Costo, sin_costo = @SinCosto
            where negocio_id = @negocioId and producto_id = @productoId
            """, new { negocioId, productoId, existencias.Cantidad, existencias.Costo, existencias.SinCosto }, transaccion);
    }

    /// <summary>El último precio es el de la fecha más nueva. Sin Costo, solo queda que se le compra a ese Proveedor.</summary>
    private static async Task RecordarPrecio(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid productoId, Guid? proveedorId, decimal? costo, DateOnly fecha)
    {
        if (proveedorId is null) return;
        await AgregarProveedor(conexion, transaccion, negocioId, productoId, proveedorId.Value);
        if (costo is null) return;
        await conexion.ExecuteAsync(
            """
            update producto_proveedor set ultimo_precio = @costo, ultimo_precio_fecha = @fecha
            where negocio_id = @negocioId and producto_id = @productoId and proveedor_id = @proveedorId
              and (ultimo_precio_fecha is null or ultimo_precio_fecha <= @fecha)
            """, new { negocioId, productoId, proveedorId, costo, fecha }, transaccion);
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
        // Después de guardada solo se le completa el Costo a una línea: las dos consultas no necesitan ir en una transacción.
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
            "select producto_id, cantidad, costo, sin_costo from existencias where negocio_id = @negocioId", new { negocioId })];
    }
}
