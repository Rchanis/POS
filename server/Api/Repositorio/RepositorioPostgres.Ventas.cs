using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeCliente(
        Guid Id, string Nombre, string Telefono, bool PuedeFiar, decimal? Limite, decimal Saldo);

    private record FilaDeVenta(
        Guid Id, Guid EncargoId, Guid TurnoId, string Numero, Guid VendidaPor, DateTime VendidaEn, decimal AnticipoUsado,
        decimal Fiado, decimal? SaldoNuevo, string Usuario);

    private record FilaDeLineaVendida(
        Guid VentaId, Guid LineaId, Guid? ProductoId, string Descripcion, decimal Cantidad, decimal Precio, decimal? Costo,
        bool Repetida);

    private record FilaDePago(
        Guid VentaId, string Forma, decimal Monto, decimal? Recibido, string? Referencia, Guid? FotoId);

    private record FilaDeDevuelto(
        Guid Id, Guid EncargoId, Guid TurnoId, decimal Monto, string Metodo, Guid DevueltoPor, DateTime DevueltoEn,
        string Usuario);

    public async Task<string?> CrearVenta(Venta venta, bool yaPaso)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @NegocioId and id = @EncargoId for update", venta, transaccion);
        if (await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from venta where negocio_id = @NegocioId and id = @Id)", venta, transaccion))
            return null;
        var encargo = (await LeerEncargos(conexion, transaccion, venta.NegocioId, venta.EncargoId)).SingleOrDefault();
        if (encargo is null) return "encargo_desconocido";
        // Siempre después del Encargo: dos entregas del mismo Cliente a la vez no pasan las dos del Límite.
        await conexion.ExecuteAsync(
            "select 1 from cliente where negocio_id = @NegocioId and id = @ClienteId for no key update", encargo, transaccion);
        var cliente = (await LeerClientes(conexion, transaccion, venta.NegocioId, encargo.ClienteId)).Single();
        var bloquea = await conexion.ExecuteScalarAsync<bool>(
            "select limite_bloquea from negocio where id = @NegocioId", venta, transaccion);
        (var rechazo, venta) = venta.Completar(encargo, cliente, bloquea, yaPaso);
        if (rechazo is not null) return rechazo;

        if (await conexion.ExecuteAsync(
                "insert into documento (negocio_id, numero, id) values (@NegocioId, @Numero, @Id) on conflict do nothing",
                venta, transaccion) == 0) return "numero_repetido";
        await conexion.ExecuteAsync(
            """
            insert into venta (negocio_id, id, encargo_id, turno_id, vendida_por, vendida_en, total, anticipo_usado, fiado,
              saldo_nuevo)
            values (@NegocioId, @Id, @EncargoId, @TurnoId, @VendidaPor, @VendidaEn, @Total, @AnticipoUsado, @Fiado,
              @SaldoNuevo)
            """, venta, transaccion);
        await conexion.ExecuteAsync(
            """
            insert into venta_linea (negocio_id, venta_id, encargo_id, linea_id, orden, producto_id, descripcion, cantidad,
              precio, costo, repetida)
            values (@NegocioId, @VentaId, @EncargoId, @Id, @orden, @ProductoId, @Descripcion, @Cantidad, @Precio, @Costo,
              @Repetida)
            """,
            venta.Lineas.Select((l, orden) => new
            {
                venta.NegocioId,
                VentaId = venta.Id,
                venta.EncargoId,
                l.Id,
                orden,
                l.ProductoId,
                l.Descripcion,
                l.Cantidad,
                l.Precio,
                l.Costo,
                l.Repetida,
            }), transaccion);
        await conexion.ExecuteAsync(
            """
            insert into venta_pago (negocio_id, venta_id, forma, orden, monto, recibido, referencia, foto_id)
            values (@NegocioId, @VentaId, @Forma, @orden, @Monto, @Recibido, @Referencia, @FotoId)
            """,
            venta.Pagos.Select((p, orden) => new
            {
                venta.NegocioId,
                VentaId = venta.Id,
                Forma = p.Forma.ToString(),
                orden,
                p.Monto,
                p.Recibido,
                p.Referencia,
                p.FotoId,
            }), transaccion);
        await conexion.ExecuteAsync(
            """
            update encargo_linea set estado = 'Entregado'
            where negocio_id = @NegocioId and encargo_id = @EncargoId and id = @Id
            """, venta.Lineas.Select(l => new { venta.NegocioId, venta.EncargoId, l.Id }), transaccion);
        if (venta.Fiado != 0)
            await conexion.ExecuteAsync(
                """
                insert into movimiento_de_saldo (negocio_id, id, cliente_id, en, monto)
                values (@NegocioId, @Id, @ClienteId, @VendidaEn, @Fiado)
                """, new { venta.NegocioId, venta.Id, encargo.ClienteId, venta.VendidaEn, venta.Fiado }, transaccion);
        if (venta.Devuelto is { } devuelto) await InsertarDevuelto(conexion, transaccion, devuelto);
        await transaccion.CommitAsync();
        return null;
    }

    public async Task<string?> DevolverAnticipo(AnticipoDevuelto devuelto, bool soloSiSobra)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @NegocioId and id = @EncargoId for update", devuelto, transaccion);
        if (await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from anticipo_devuelto where negocio_id = @NegocioId and id = @Id)",
                devuelto, transaccion)) return null;
        var encargo = (await LeerEncargos(conexion, transaccion, devuelto.NegocioId, devuelto.EncargoId)).SingleOrDefault();
        if (encargo is null) return "encargo_desconocido";
        if (soloSiSobra && devuelto.Monto > encargo.Sobra) return "devolucion_de_mas";
        await InsertarDevuelto(conexion, transaccion, devuelto);
        await transaccion.CommitAsync();
        return null;
    }

    public async Task<bool> CambiarFiado(Guid negocioId, Guid clienteId, bool puedeFiar, decimal? limite)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteAsync(
            """
            update cliente set puede_fiar = @puedeFiar, limite = @limite
            where negocio_id = @negocioId and id = @clienteId
            """, new { negocioId, clienteId, puedeFiar, limite }) > 0;
    }

    public async Task<bool> LimiteBloquea(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteScalarAsync<bool>(
            "select limite_bloquea from negocio where id = @negocioId", new { negocioId });
    }

    public async Task GuardarLimiteBloquea(Guid negocioId, bool bloquea)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            "update negocio set limite_bloquea = @bloquea where id = @negocioId", new { negocioId, bloquea });
    }

    private static Task InsertarDevuelto(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, AnticipoDevuelto devuelto) => conexion.ExecuteAsync(
            """
            insert into anticipo_devuelto (negocio_id, id, encargo_id, turno_id, monto, metodo, devuelto_por, devuelto_en)
            values (@NegocioId, @Id, @EncargoId, @TurnoId, @Monto, @MetodoTexto, @DevueltoPor, @DevueltoEn)
            """,
            new
            {
                devuelto.NegocioId,
                devuelto.Id,
                devuelto.EncargoId,
                devuelto.TurnoId,
                devuelto.Monto,
                MetodoTexto = devuelto.Metodo.ToString(),
                devuelto.DevueltoPor,
                devuelto.DevueltoEn,
            }, transaccion);

    /// <summary>Uno, o todos sin <paramref name="clienteId"/>, con su Saldo.</summary>
    private static async Task<IEnumerable<Cliente>> LeerClientes(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? clienteId) =>
        (await conexion.QueryAsync<FilaDeCliente>(
            """
            select c.id, c.nombre, c.telefono, c.puede_fiar, c.limite,
              coalesce((select sum(m.monto) from movimiento_de_saldo m
                where m.negocio_id = c.negocio_id and m.cliente_id = c.id), 0) as saldo
            from cliente c where c.negocio_id = @negocioId and (@clienteId::uuid is null or c.id = @clienteId)
            """, new { negocioId, clienteId }, transaccion)).Select(c => new Cliente(negocioId, c.Id, c.Nombre, c.Telefono)
            {
                PuedeFiar = c.PuedeFiar,
                Limite = c.Limite,
                Saldo = c.Saldo,
            });

    /// <summary>Por Encargo, de la más vieja a la más nueva. Sin <paramref name="encargoId"/>, las de todos.</summary>
    private static async Task<ILookup<Guid, Venta>> LeerVentas(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId)
    {
        var cuales = new { negocioId, encargoId };
        var lineas = (await conexion.QueryAsync<FilaDeLineaVendida>(
            """
            select venta_id, linea_id, producto_id, descripcion, cantidad, precio, costo, repetida from venta_linea
            where negocio_id = @negocioId and (@encargoId::uuid is null or encargo_id = @encargoId) order by orden
            """, cuales, transaccion)).ToLookup(l => l.VentaId);
        var pagos = (await conexion.QueryAsync<FilaDePago>(
            """
            select p.venta_id, p.forma, p.monto, p.recibido, p.referencia, p.foto_id
            from venta_pago p
            join venta v on v.negocio_id = p.negocio_id and v.id = p.venta_id
            where p.negocio_id = @negocioId and (@encargoId::uuid is null or v.encargo_id = @encargoId) order by p.orden
            """, cuales, transaccion)).ToLookup(p => p.VentaId);
        return (await conexion.QueryAsync<FilaDeVenta>(
            """
            select v.id, v.encargo_id, v.turno_id, d.numero, v.vendida_por, v.vendida_en, v.anticipo_usado, v.fiado,
              v.saldo_nuevo, u.nombre as usuario
            from venta v
            join documento d on d.negocio_id = v.negocio_id and d.id = v.id
            join usuario u on u.negocio_id = v.negocio_id and u.id = v.vendida_por
            where v.negocio_id = @negocioId and (@encargoId::uuid is null or v.encargo_id = @encargoId)
            order by v.vendida_en, d.numero
            """, cuales, transaccion)).ToLookup(v => v.EncargoId, v => new Venta(
                negocioId, v.Id, v.EncargoId, v.TurnoId, v.Numero, v.VendidaPor, v.VendidaEn,
                [
                    .. lineas[v.Id].Select(l => new LineaVendida(l.LineaId, l.Precio)
                    {
                        ProductoId = l.ProductoId,
                        Descripcion = l.Descripcion,
                        Cantidad = l.Cantidad,
                        Costo = l.Costo,
                        Repetida = l.Repetida,
                    }),
                ],
                [.. pagos[v.Id].Select(p => new Pago(
                    Enum.Parse<FormaDePago>(p.Forma), p.Monto, p.Recibido, p.Referencia, p.FotoId))])
            {
                AnticipoUsado = v.AnticipoUsado,
                Fiado = v.Fiado,
                SaldoNuevo = v.SaldoNuevo,
                Usuario = v.Usuario,
            });
    }

    /// <summary>Por Encargo, de lo más viejo a lo más nuevo. Sin <paramref name="encargoId"/>, lo de todos.</summary>
    private static async Task<ILookup<Guid, AnticipoDevuelto>> LeerDevueltos(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId) =>
        (await conexion.QueryAsync<FilaDeDevuelto>(
            """
            select a.id, a.encargo_id, a.turno_id, a.monto, a.metodo, a.devuelto_por, a.devuelto_en, u.nombre as usuario
            from anticipo_devuelto a
            join usuario u on u.negocio_id = a.negocio_id and u.id = a.devuelto_por
            where a.negocio_id = @negocioId and (@encargoId::uuid is null or a.encargo_id = @encargoId)
            order by a.devuelto_en, a.id
            """, new { negocioId, encargoId }, transaccion)).ToLookup(d => d.EncargoId, d => new AnticipoDevuelto(
                negocioId, d.Id, d.EncargoId, d.TurnoId, d.Monto, Enum.Parse<MetodoDePago>(d.Metodo), d.DevueltoPor,
                d.DevueltoEn)
            {
                Usuario = d.Usuario,
            });
}
