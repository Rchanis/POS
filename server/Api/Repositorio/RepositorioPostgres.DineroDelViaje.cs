using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaDeViajeAnterior(Guid Id, DateOnly LlegoEl);

    public Task<bool> GuardarSalida(SalidaDeEfectivo salida) => GuardarEnElViaje(salida.NegocioId, salida.ViajeId,
        """
        insert into salida_de_efectivo (negocio_id, id, turno_id, viaje_id, monto, usuario_id, en)
        values (@NegocioId, @Id, @TurnoId, @ViajeId, @Monto, @UsuarioId, @En) on conflict (negocio_id, id) do nothing
        """, viajeId => salida with { ViajeId = viajeId });

    public Task<bool> GuardarGasto(Gasto gasto) => GuardarEnElViaje(gasto.NegocioId, gasto.ViajeId,
        """
        insert into gasto_del_viaje (negocio_id, id, viaje_id, motivo, monto, usuario_id, en)
        values (@NegocioId, @Id, @ViajeId, @Motivo, @Monto, @UsuarioId, @En) on conflict (negocio_id, id) do nothing
        """, viajeId => gasto with { ViajeId = viajeId });

    private async Task<bool> GuardarEnElViaje(Guid negocioId, Guid? viajeId, string insertar, Func<Guid, object> fila)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // Solo sin ViajeId puede no haber ninguno todavía.
        if (viajeId is null) await BloquearViajeAbierto(conexion, transaccion, negocioId);
        if (await conexion.QuerySingleOrDefaultAsync<Guid?>(
                """
                select id from viaje where negocio_id = @negocioId and (@viajeId::uuid is null or id = @viajeId)
                order by abierto_en fetch first 1 row only
                """, new { negocioId, viajeId }, transaccion) is not { } suyo) return false;
        await conexion.ExecuteAsync(insertar, fila(suyo), transaccion);
        await transaccion.CommitAsync();
        return true;
    }

    public async Task<bool> QuitarGasto(Guid negocioId, Guid gastoId, DateTime en)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteAsync(
            """
            update gasto_del_viaje set quitado_en = coalesce(quitado_en, @en)
            where negocio_id = @negocioId and id = @gastoId
            """, new { negocioId, gastoId, en }) > 0;
    }

    public async Task<DineroDelViaje> DineroDelViaje(Guid negocioId, Guid viajeId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return (await LeerDinero(conexion, negocioId, [viajeId]))(viajeId);
    }

    public async Task<IReadOnlyList<ViajeAnterior>> ViajesAnteriores(Guid negocioId, int cuantos)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var viajes = (await conexion.QueryAsync<FilaDeViajeAnterior>(
            """
            select id, llego_el from viaje where negocio_id = @negocioId and cerrado_en is not null
            order by llego_el desc, cerrado_en desc limit @cuantos
            """, new { negocioId, cuantos })).ToList();
        Guid[] ids = [.. viajes.Select(v => v.Id)];
        var cosas = await LeerRecibido(conexion, negocioId, ids);
        var dinero = await LeerDinero(conexion, negocioId, ids);
        return [.. viajes.Select(v => new ViajeAnterior(v.Id, v.LlegoEl, [.. cosas[v.Id]], dinero(v.Id)))];
    }

    private static async Task<Func<Guid, DineroDelViaje>> LeerDinero(
        NpgsqlConnection conexion, Guid negocioId, Guid[] viajes)
    {
        var salidas = (await conexion.QueryAsync<SalidaDeEfectivo>(
            """
            select negocio_id, id, turno_id, viaje_id, monto, usuario_id, en from salida_de_efectivo
            where negocio_id = @negocioId and viaje_id = any(@viajes) order by en, id
            """, new { negocioId, viajes })).ToLookup(s => s.ViajeId);
        var gastos = (await conexion.QueryAsync<Gasto>(
            """
            select negocio_id, id, viaje_id, motivo, monto, usuario_id, en from gasto_del_viaje
            where negocio_id = @negocioId and viaje_id = any(@viajes) and quitado_en is null order by en, id
            """, new { negocioId, viajes })).ToLookup(g => g.ViajeId);
        return viajeId => new([.. salidas[viajeId]], [.. gastos[viajeId]]);
    }
}
