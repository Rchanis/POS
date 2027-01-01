using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private const string ContarCompradas =
        """
        select count(*)::int from viaje_linea v
        join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is null
        left join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
        where v.negocio_id = @negocioId and v.estado = 'Comprado'
          and (l.estado is null or l.estado not in ('Tienda', 'Entregado')) and l.entrada_numero is null
        """;

    private const string ColumnasDelViaje =
        """
        v.encargo_id, v.linea_id, v.producto_id, v.estado, v.cantidad_comprada, v.proveedor_comprado_id, v.precio,
        v.marca_en, v.comprado_en, v.proveedor_id, v.proveedor_en, v.cantidad, v.agregado, v.de_la_tienda_en
        """;

    private const string LeerDeUnViaje =
        $"select {ColumnasDelViaje} from viaje_linea v where v.negocio_id = @negocioId and v.viaje_id = @viajeId";

    private record FilaDelViaje(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, string? Estado, decimal? CantidadComprada,
        Guid? ProveedorCompradoId, decimal? Precio, DateTime? MarcaEn, DateTime? CompradoEn, Guid? ProveedorId,
        DateTime? ProveedorEn, decimal? Cantidad, bool? Agregado, DateTime? DeLaTiendaEn)
    {
        public LineaDelViaje Linea => new(new Cosa(EncargoId, LineaId, ProductoId))
        {
            Marca = Estado is null ? null : new(Enum.Parse<EstadoEnLista>(Estado), CantidadComprada, ProveedorCompradoId, Precio),
            MarcaEn = MarcaEn,
            CompradoEn = CompradoEn,
            ProveedorId = ProveedorId,
            ProveedorEn = ProveedorEn,
            DeLaTienda = Agregado is { } agregado ? new(Cantidad, agregado) : null,
            DeLaTiendaEn = DeLaTiendaEn,
        };
    }

    public async Task<ResultadoDeCambio> CambiarLista(
        Guid negocioId, Guid operacionId, CambioDeLista cambio, bool soloSiEstaEncendida)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var (ahora, cosa) = (DateTime.UtcNow, cambio.Cosa);
        // Choca con el "for update" de GuardarFuncion al apagar: o esto se guarda antes, o ve la Función apagada.
        await conexion.ExecuteAsync("select 1 from negocio where id = @negocioId for key share", new { negocioId }, transaccion);
        var viajeId = await BloquearViajeAbierto(conexion, transaccion, negocioId);
        if (await conexion.ExecuteAsync(
                "insert into viaje_cambio (negocio_id, id) values (@negocioId, @operacionId) on conflict do nothing",
                new { negocioId, operacionId }, transaccion) == 0) return ResultadoDeCambio.Hecho;
        if (soloSiEstaEncendida && !await conexion.ExecuteScalarAsync<bool>(
                "select exists (select 1 from funcion_encendida where negocio_id = @negocioId and funcion = 'Compras')",
                new { negocioId }, transaccion)) return ResultadoDeCambio.FuncionApagada;

        EstadoDeLinea? deEncargo = null;
        var llave = new { negocioId, viajeId, cosa.EncargoId, cosa.LineaId, cosa.ProductoId };
        if (cosa.ProductoId is null)
        {
            await conexion.ExecuteAsync(
                "select 1 from encargo where negocio_id = @negocioId and id = @EncargoId for update", llave, transaccion);
            if (await conexion.ExecuteScalarAsync<string?>(
                    "select estado from encargo_linea where negocio_id = @negocioId and encargo_id = @EncargoId and id = @LineaId",
                    llave, transaccion) is not { } estado) return ResultadoDeCambio.NoExiste;
            deEncargo = Enum.Parse<EstadoDeLinea>(estado);
        }
        else if (!await conexion.ExecuteScalarAsync<bool>(
                     "select exists (select 1 from producto where negocio_id = @negocioId and id = @ProductoId)",
                     llave, transaccion))
        {
            return ResultadoDeCambio.NoExiste;
        }

        var suViaje = cambio.ViajeId ?? await conexion.QuerySingleAsync<Guid>(
            "select id from viaje where negocio_id = @negocioId order by abierto_en fetch first 1 row only", llave, transaccion);
        if (suViaje != viajeId)
        {
            var tieneHabitual = await conexion.ExecuteScalarAsync<bool>(
                """
                select exists (
                  select 1 from proveedor_habitual where negocio_id = @negocioId and producto_id = coalesce(@ProductoId, (
                    select producto_id from encargo_linea
                    where negocio_id = @negocioId and encargo_id = @EncargoId and id = @LineaId)))
                """, llave, transaccion);
            var (alCerrar, resto) = (await LeerLinea(conexion, transaccion, negocioId, suViaje, cosa))
                .CambiarCerrada(cambio, tieneHabitual);
            if (resto is null) return alCerrar;
            cambio = resto;
        }

        var (linea, resultado) =
            (await LeerLinea(conexion, transaccion, negocioId, viajeId, cosa)).Con(cambio, ahora, deEncargo);
        if (resultado != ResultadoDeCambio.Hecho) return resultado;

        await GuardarLinea(conexion, transaccion, negocioId, viajeId, linea);
        if (cambio.Marca is not null)
            await conexion.ExecuteAsync(
                """
                update encargo_linea set estado = @estado
                where negocio_id = @negocioId and encargo_id = @EncargoId and id = @LineaId
                  and estado in ('Pendiente', 'Comprado')
                """,
                new
                {
                    negocioId,
                    cosa.EncargoId,
                    cosa.LineaId,
                    estado = (linea.Comprada ? EstadoDeLinea.Comprado : EstadoDeLinea.Pendiente).ToString(),
                }, transaccion);
        await transaccion.CommitAsync();
        return resultado;
    }

    /// <summary>De uno en uno: todo lo que cambie el Viaje abierto bloquea primero su fila. Lo abre si no hay.</summary>
    private static async Task<Guid> BloquearViajeAbierto(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId)
    {
        while (true)
        {
            // Si otro dispositivo lo está abriendo a la vez, aquí espera a que termine y usa el suyo.
            await conexion.ExecuteAsync(
                """
                insert into viaje (negocio_id, id, abierto_en) values (@negocioId, @id, @ahora)
                on conflict (negocio_id) where cerrado_en is null do nothing
                """, new { negocioId, id = Guid.NewGuid(), ahora = DateTime.UtcNow }, transaccion);
            // Si mientras esperaba se cerró, no encuentra ninguno: la próxima vuelta ya ve el siguiente.
            if (await conexion.QuerySingleOrDefaultAsync<Guid?>(
                    "select id from viaje where negocio_id = @negocioId and cerrado_en is null for update",
                    new { negocioId }, transaccion) is { } viajeId) return viajeId;
        }
    }

    /// <summary>Como está guardada en ese Viaje, o vacía.</summary>
    private static async Task<LineaDelViaje> LeerLinea(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId, Guid viajeId, Cosa cosa) =>
        (await conexion.QuerySingleOrDefaultAsync<FilaDelViaje>(
            $"""
            {LeerDeUnViaje} and v.encargo_id is not distinct from @EncargoId
              and v.linea_id is not distinct from @LineaId and v.producto_id is not distinct from @ProductoId
            """, new { negocioId, viajeId, cosa.EncargoId, cosa.LineaId, cosa.ProductoId }, transaccion))?.Linea ?? new(cosa);

    private static Task GuardarLinea(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId, Guid viajeId, LineaDelViaje linea) =>
        conexion.ExecuteAsync(
            """
            insert into viaje_linea (negocio_id, viaje_id, encargo_id, linea_id, producto_id, estado, cantidad_comprada,
              proveedor_comprado_id, precio, marca_en, comprado_en, proveedor_id, proveedor_en, cantidad, agregado,
              de_la_tienda_en)
            values (@negocioId, @viajeId, @EncargoId, @LineaId, @ProductoId, @Estado, @CantidadComprada,
              @ProveedorCompradoId, @Precio, @MarcaEn, @CompradoEn, @ProveedorId, @ProveedorEn, @Cantidad, @Agregado,
              @DeLaTiendaEn)
            on conflict (negocio_id, viaje_id, encargo_id, linea_id, producto_id) do update
            set estado = excluded.estado, cantidad_comprada = excluded.cantidad_comprada,
              proveedor_comprado_id = excluded.proveedor_comprado_id, precio = excluded.precio, marca_en = excluded.marca_en,
              comprado_en = excluded.comprado_en,
              proveedor_id = excluded.proveedor_id, proveedor_en = excluded.proveedor_en, cantidad = excluded.cantidad,
              agregado = excluded.agregado, de_la_tienda_en = excluded.de_la_tienda_en
            """,
            new
            {
                negocioId,
                viajeId,
                linea.Cosa.EncargoId,
                linea.Cosa.LineaId,
                linea.Cosa.ProductoId,
                Estado = linea.Marca?.Estado.ToString(),
                CantidadComprada = linea.Marca?.Cantidad,
                ProveedorCompradoId = linea.Marca?.ProveedorId,
                linea.Marca?.Precio,
                linea.MarcaEn,
                linea.CompradoEn,
                linea.ProveedorId,
                linea.ProveedorEn,
                linea.DeLaTienda?.Cantidad,
                linea.DeLaTienda?.Agregado,
                linea.DeLaTiendaEn,
            }, transaccion);

    public async Task<IReadOnlyList<LineaDelViaje>> LineasDelViaje(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. (await conexion.QueryAsync<FilaDelViaje>(
            $"""
            select {ColumnasDelViaje} from viaje_linea v
            join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is null
            where v.negocio_id = @negocioId
            """, new { negocioId })).Select(f => f.Linea)];
    }

    public async Task<int> CosasCompradas(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteScalarAsync<int>(ContarCompradas, new { negocioId });
    }

    public async Task<IReadOnlyDictionary<Guid, decimal>> Minimos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return (await conexion.QueryAsync<(Guid ProductoId, decimal Minimo)>(
            "select id, minimo from producto where negocio_id = @negocioId and minimo is not null", new { negocioId }))
            .ToDictionary(m => m.ProductoId, m => m.Minimo);
    }

    public async Task<bool> GuardarMinimo(Guid negocioId, Guid productoId, decimal? minimo)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteAsync(
            "update producto set minimo = @minimo where negocio_id = @negocioId and id = @productoId",
            new { negocioId, productoId, minimo }) > 0;
    }
}
