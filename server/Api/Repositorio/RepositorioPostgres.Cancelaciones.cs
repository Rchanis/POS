using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeCancelacion(
        Guid Id, Guid EncargoId, string Motivo, string? Destino, decimal Monto, Guid CanceladoPor, DateTime CanceladoEn,
        string Usuario);

    public async Task<string?> Cancelar(CancelacionPedida pedida)
    {
        var cancelacion = pedida.Cancelacion;
        var negocioId = cancelacion.NegocioId;
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await BloquearInventario(conexion, transaccion, negocioId);
        await conexion.ExecuteAsync(
            "select 1 from viaje where negocio_id = @negocioId and cerrado_en is null for update", new { negocioId }, transaccion);
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @NegocioId and id = @EncargoId for update", cancelacion, transaccion);
        if (await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from cancelacion where negocio_id = @NegocioId and id = @Id)", cancelacion, transaccion))
            return null;
        var encargo = (await LeerEncargos(conexion, transaccion, negocioId, cancelacion.EncargoId)).SingleOrDefault();
        if (encargo is null) return "encargo_desconocido";
        if (pedida.Revisar(encargo) is { } rechazo) return rechazo;

        await conexion.ExecuteAsync(
            """
            insert into cancelacion (negocio_id, id, encargo_id, motivo, destino, monto, cancelado_por, cancelado_en)
            values (@NegocioId, @Id, @EncargoId, @motivo, @destino, @Monto, @CanceladoPor, @CanceladoEn)
            """,
            new
            {
                cancelacion.NegocioId,
                cancelacion.Id,
                cancelacion.EncargoId,
                motivo = cancelacion.Motivo.ToString(),
                destino = cancelacion.Destino?.ToString(),
                cancelacion.Monto,
                cancelacion.CanceladoPor,
                cancelacion.CanceladoEn,
            }, transaccion);

        var entra = pedida.LoQueEntra(encargo, await CostosDelViajeAbierto(conexion, transaccion, negocioId, encargo.Id));
        if (entra is not null)
        {
            foreach (var producto in entra.Nuevos) await CrearProducto(conexion, transaccion, producto);
            if (!await RegistrarEntrada(conexion, transaccion, entra.Entrada))
                throw new InvalidOperationException("Ya hay una Entrada con el id de esta Cancelación.");
        }
        await conexion.ExecuteAsync(
            """
            update encargo_linea set estado = 'Cancelado', entrada_numero = @numero
            where negocio_id = @negocioId and encargo_id = @Id and id = @linea
            """,
            pedida.Lineas.Select(linea => new
            {
                negocioId,
                encargo.Id,
                linea,
                numero = entra?.Numeros.TryGetValue(linea, out var numero) == true ? numero : (int?)null,
            }), transaccion);

        foreach (var devuelto in pedida.Devueltos)
        {
            await InsertarDevuelto(conexion, transaccion, devuelto);
            if (devuelto.Metodo == MetodoDePago.SaldoAFavor)
                await MoverSaldo(conexion, transaccion, negocioId, devuelto.Id, encargo.ClienteId, devuelto.DevueltoEn, -devuelto.Monto);
        }
        await transaccion.CommitAsync();
        return null;
    }

    private static Task MoverSaldo(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid id, Guid clienteId, DateTime en, decimal monto) => conexion.ExecuteAsync(
            """
            insert into movimiento_de_saldo (negocio_id, id, cliente_id, en, monto)
            values (@negocioId, @id, @clienteId, @en, @monto)
            """, new { negocioId, id, clienteId, en, monto }, transaccion);

    /// <summary>Lo que se pagó por lo que se marcó "Llegó" antes de cerrar su Viaje.</summary>
    private static async Task<IReadOnlyDictionary<Guid, decimal>> CostosDelViajeAbierto(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId, Guid encargoId) =>
        (await conexion.QueryAsync<(Guid LineaId, decimal Precio)>(
            """
            select v.linea_id, v.precio from viaje_linea v
            join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is null
            where v.negocio_id = @negocioId and v.encargo_id = @encargoId and v.estado = 'Comprado' and v.precio is not null
            """, new { negocioId, encargoId }, transaccion)).ToDictionary(c => c.LineaId, c => c.Precio);

    /// <summary>
    /// Si esa línea de Entrada es de algo cancelado, guarda su Costo también en el Encargo y en el Viaje cerrado que lo trajo
    /// sin él. Dice si sigue en Existencias: falso cuando otra Caja ya lo había entregado.
    /// </summary>
    private static async Task<bool> CompletarCostoDeCancelado(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid entradaId, int numero, Guid productoId, decimal costo)
    {
        var (encargoId, lineaId, estado) = await conexion.QuerySingleOrDefaultAsync<(Guid?, Guid, string)>(
            """
            select l.encargo_id, l.id, l.estado from encargo_linea l
            join cancelacion c on c.negocio_id = l.negocio_id and c.encargo_id = l.encargo_id
            where c.negocio_id = @negocioId and c.id = @entradaId and l.entrada_numero = @numero
            """, new { negocioId, entradaId, numero }, transaccion);
        if (encargoId is null) return true;
        var llave = new { negocioId, encargoId, lineaId, costo };
        await conexion.ExecuteAsync(
            """
            update encargo_linea set costo = @costo
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId and costo is null
            """, llave, transaccion);
        var (viajeId, proveedorId, fecha) = await conexion.QueryFirstOrDefaultAsync<(Guid?, Guid?, DateOnly)>(
            """
            select v.viaje_id, v.proveedor_comprado_id, viaje.llego_el from viaje_linea v
            join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is not null
            where v.negocio_id = @negocioId and v.encargo_id = @encargoId and v.linea_id = @lineaId
              and v.estado = 'Comprado' and v.precio is null
            order by viaje.cerrado_en desc
            """, llave, transaccion);
        if (viajeId is not null)
        {
            await conexion.ExecuteAsync(
                """
                update viaje_linea set precio = @costo
                where negocio_id = @negocioId and viaje_id = @viajeId and encargo_id = @encargoId and linea_id = @lineaId
                """, new { negocioId, viajeId, encargoId, lineaId, costo }, transaccion);
            await RecordarPrecio(conexion, transaccion, negocioId, productoId, proveedorId, costo, fecha);
        }
        return estado != nameof(EstadoDeLinea.Entregado);
    }

    /// <summary>
    /// Otra Caja ya había entregado sin conexión algo que se canceló después: sale de Existencias, a donde entró al cancelar.
    /// </summary>
    private static async Task SacarLoCancelado(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Encargo encargo, Venta venta)
    {
        foreach (var linea in encargo.Lineas.Where(l => l is { Estado: EstadoDeLinea.Cancelado, EntradaNumero: not null }
                     && venta.Lineas.Any(v => v.Id == l.Id)))
        {
            var (productoId, costo) = await conexion.QuerySingleAsync<(Guid, decimal?)>(
                """
                select producto_id, costo from entrada_linea
                where negocio_id = @NegocioId and entrada_id = @entradaId and numero = @EntradaNumero
                """, new { encargo.NegocioId, entradaId = encargo.Cancelacion!.Id, linea.EntradaNumero }, transaccion);
            await CambiarExistencias(conexion, transaccion, encargo.NegocioId, productoId,
                e => e.Sacar(linea.Cantidad, sinCosto: costo is null));
        }
    }

    /// <summary>Por Encargo. Sin <paramref name="encargoId"/>, las de todos.</summary>
    private static async Task<IReadOnlyDictionary<Guid, Cancelacion>> LeerCancelaciones(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId) =>
        (await conexion.QueryAsync<FilaDeCancelacion>(
            """
            select c.id, c.encargo_id, c.motivo, c.destino, c.monto, c.cancelado_por, c.cancelado_en, u.nombre as usuario
            from cancelacion c
            join usuario u on u.negocio_id = c.negocio_id and u.id = c.cancelado_por
            where c.negocio_id = @negocioId and (@encargoId::uuid is null or c.encargo_id = @encargoId)
            """, new { negocioId, encargoId }, transaccion)).ToDictionary(c => c.EncargoId, c => new Cancelacion(
                negocioId, c.Id, c.EncargoId, Enum.Parse<MotivoDeCancelar>(c.Motivo),
                c.Destino is null ? null : Enum.Parse<DestinoDelAnticipo>(c.Destino), c.Monto, c.CanceladoPor, c.CanceladoEn)
            {
                Usuario = c.Usuario,
            });
}
