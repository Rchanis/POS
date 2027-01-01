using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeTurno(
        Guid CajaId, Guid AbiertoPor, DateTime AbiertoEn, decimal FondoInicial, string Serie, Guid? CortadoPor,
        DateTime? CortadoEn, decimal? Esperado, decimal? Contado);

    private record FilaDeAnticipo(
        Guid Id, Guid EncargoId, Guid TurnoId, string Numero, decimal Monto, string Metodo, string? Referencia,
        Guid? FotoId, Guid RecibidoPor, DateTime RecibidoEn, decimal Total, decimal Dejado, string Usuario);

    public async Task<Caja> RegistrarCaja(Guid negocioId, Guid id)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // De una en una por Negocio, para que dos no se lleven la misma serie.
        await conexion.ExecuteAsync(
            "select 1 from negocio where id = @negocioId for no key update", new { negocioId }, transaccion);
        var guardada = await conexion.QuerySingleOrDefaultAsync<Caja>(
            "select negocio_id, id, nombre, serie from caja where negocio_id = @negocioId and id = @id",
            new { negocioId, id }, transaccion);
        if (guardada is not null) return guardada;
        var numero = 1 + await conexion.ExecuteScalarAsync<int>(
            "select count(*)::int from caja where negocio_id = @negocioId", new { negocioId }, transaccion);
        var caja = new Caja(negocioId, id, $"Caja {numero}", $"C{numero}");
        await conexion.ExecuteAsync(
            "insert into caja (negocio_id, id, nombre, serie) values (@NegocioId, @Id, @Nombre, @Serie)", caja, transaccion);
        await transaccion.CommitAsync();
        return caja;
    }

    public async Task<string?> AbrirTurno(Turno turno)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // Una apertura a la vez por Caja, para que no queden dos Turnos abiertos.
        var caja = await conexion.ExecuteScalarAsync<int?>(
            "select 1 from caja where negocio_id = @NegocioId and id = @CajaId for no key update", turno, transaccion);
        if (await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from turno where negocio_id = @NegocioId and id = @Id)", turno, transaccion))
            return null;
        if (caja is null) return "caja_desconocida";
        if (await conexion.ExecuteScalarAsync<bool>(
                """
                select exists (select 1 from turno t where t.negocio_id = @NegocioId and t.caja_id = @CajaId and not exists
                  (select 1 from corte_de_caja c where c.negocio_id = t.negocio_id and c.turno_id = t.id))
                """, turno, transaccion)) return "turno_abierto";
        await conexion.ExecuteAsync(
            """
            insert into turno (negocio_id, id, caja_id, abierto_por, abierto_en, fondo_inicial)
            values (@NegocioId, @Id, @CajaId, @AbiertoPor, @AbiertoEn, @FondoInicial)
            """, turno, transaccion);
        await transaccion.CommitAsync();
        return null;
    }

    public async Task<Turno?> Turno(Guid negocioId, Guid turnoId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var fila = await conexion.QuerySingleOrDefaultAsync<FilaDeTurno>(
            """
            select t.caja_id, t.abierto_por, t.abierto_en, t.fondo_inicial, c.serie, k.cortado_por, k.cortado_en,
              k.esperado, k.contado
            from turno t
            join caja c on c.negocio_id = t.negocio_id and c.id = t.caja_id
            left join corte_de_caja k on k.negocio_id = t.negocio_id and k.turno_id = t.id
            where t.negocio_id = @negocioId and t.id = @turnoId
            """, new { negocioId, turnoId });
        return fila is null ? null
            : new Turno(negocioId, turnoId, fila.CajaId, fila.AbiertoPor, fila.AbiertoEn, fila.FondoInicial)
            {
                Serie = fila.Serie,
                Corte = fila.CortadoPor is { } por
                    ? new(por, fila.CortadoEn!.Value, fila.Esperado!.Value, fila.Contado!.Value)
                    : null,
            };
    }

    public async Task<bool> Cortar(Guid negocioId, Guid turnoId, CorteDeCaja corte)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var datos = new { negocioId, turnoId, corte.CortadoPor, corte.CortadoEn, corte.Esperado, corte.Contado };
        if (!await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from turno where negocio_id = @negocioId and id = @turnoId)", datos)) return false;
        await conexion.ExecuteAsync(
            """
            insert into corte_de_caja (negocio_id, turno_id, cortado_por, cortado_en, esperado, contado)
            values (@negocioId, @turnoId, @CortadoPor, @CortadoEn, @Esperado, @Contado) on conflict do nothing
            """, datos);
        return true;
    }

    public async Task<string?> CrearAnticipo(Anticipo anticipo, bool soloSiCabe)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @NegocioId and id = @EncargoId for update", anticipo, transaccion);
        if (await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from anticipo where negocio_id = @NegocioId and id = @Id)", anticipo, transaccion))
            return null;
        var encargo = (await LeerEncargos(conexion, transaccion, anticipo.NegocioId, anticipo.EncargoId)).SingleOrDefault();
        if (encargo is null) return "encargo_desconocido";
        if (soloSiCabe && anticipo.Monto > encargo.Falta) return "anticipo_de_mas";
        if (anticipo.Metodo == MetodoDePago.SaldoAFavor)
        {
            // Después del Encargo, como al entregar: dos Cajas a la vez no usan el mismo Saldo.
            await conexion.ExecuteAsync(
                "select 1 from cliente where negocio_id = @NegocioId and id = @ClienteId for no key update", encargo, transaccion);
            var cliente = (await LeerClientes(conexion, transaccion, anticipo.NegocioId, encargo.ClienteId)).Single();
            if (anticipo.Monto > cliente.AFavor) return "saldo_a_favor_no_alcanza";
            await MoverSaldo(conexion, transaccion, anticipo.NegocioId, anticipo.Id, encargo.ClienteId, anticipo.RecibidoEn, anticipo.Monto);
        }
        if (soloSiCabe) anticipo = anticipo with { Total = encargo.PorEntregar, Dejado = encargo.Dejado + anticipo.Monto };
        if (await conexion.ExecuteAsync(
                "insert into documento (negocio_id, numero, id) values (@NegocioId, @Numero, @Id) on conflict do nothing",
                anticipo, transaccion) == 0) return "numero_repetido";
        await conexion.ExecuteAsync(
            """
            insert into anticipo (negocio_id, id, encargo_id, turno_id, monto, metodo, referencia, foto_id, recibido_por,
              recibido_en, total, dejado)
            values (@NegocioId, @Id, @EncargoId, @TurnoId, @Monto, @MetodoTexto, @Referencia, @FotoId, @RecibidoPor,
              @RecibidoEn, @Total, @Dejado)
            """,
            new
            {
                anticipo.NegocioId,
                anticipo.Id,
                anticipo.EncargoId,
                anticipo.TurnoId,
                anticipo.Monto,
                MetodoTexto = anticipo.Metodo.ToString(),
                anticipo.Referencia,
                anticipo.FotoId,
                anticipo.RecibidoPor,
                anticipo.RecibidoEn,
                anticipo.Total,
                anticipo.Dejado,
            }, transaccion);
        await transaccion.CommitAsync();
        return null;
    }

    public async Task<IReadOnlyList<MetodoDePago>> MetodosConComprobante(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var metodos = await conexion.QueryAsync<string>(
            "select metodo from metodo_con_comprobante where negocio_id = @negocioId", new { negocioId });
        return [.. metodos.Select(Enum.Parse<MetodoDePago>).Order()];
    }

    public async Task PedirComprobante(Guid negocioId, MetodoDePago metodo, bool pedir)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            pedir
                ? "insert into metodo_con_comprobante (negocio_id, metodo) values (@negocioId, @metodo) on conflict do nothing"
                : "delete from metodo_con_comprobante where negocio_id = @negocioId and metodo = @metodo",
            new { negocioId, metodo = metodo.ToString() });
    }

    /// <summary>Por Encargo, del más viejo al más nuevo. Sin <paramref name="encargoId"/>, los de todos.</summary>
    private static async Task<ILookup<Guid, Anticipo>> LeerAnticipos(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId) =>
        (await conexion.QueryAsync<FilaDeAnticipo>(
            """
            select a.id, a.encargo_id, a.turno_id, d.numero, a.monto, a.metodo, a.referencia, a.foto_id, a.recibido_por,
              a.recibido_en, a.total, a.dejado, u.nombre as usuario
            from anticipo a
            join documento d on d.negocio_id = a.negocio_id and d.id = a.id
            join usuario u on u.negocio_id = a.negocio_id and u.id = a.recibido_por
            where a.negocio_id = @negocioId and (@encargoId::uuid is null or a.encargo_id = @encargoId)
            order by a.recibido_en, d.numero
            """, new { negocioId, encargoId }, transaccion)).ToLookup(a => a.EncargoId, a => new Anticipo(
                negocioId, a.Id, a.EncargoId, a.TurnoId, a.Numero, a.Monto, Enum.Parse<MetodoDePago>(a.Metodo),
                a.Referencia, a.FotoId, a.RecibidoPor, a.RecibidoEn, a.Total, a.Dejado)
            {
                Usuario = a.Usuario,
            });
}
