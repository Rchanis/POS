using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private record FilaPorLlegar(
        Guid? EncargoId, Guid? LineaId, Guid? ProductoId, Guid? DelProducto, string Nombre, decimal Cantidad,
        decimal PrecioDeVenta, Guid? ProveedorId, decimal? Costo, string? Estado, bool YaEntro, decimal? UltimoPrecio,
        decimal? CostoEstimado, DateTime? CompradoEn)
    {
        public CosaPorLlegar Por(IReadOnlyList<PrecioConfirmado> confirmados) => new CosaPorLlegar(new(EncargoId, LineaId, ProductoId), DelProducto, Nombre, Cantidad, PrecioDeVenta,
            ProveedorId, Costo, CosaPorLlegar.DestinoDe(Estado is null ? null : Enum.Parse<EstadoDeLinea>(Estado), YaEntro))
            .ComparadaCon(
                PrecioConfirmado.AlComprar(confirmados,
                    DelProducto is { } producto ? Cosa.DeLaTienda(producto) : new(EncargoId, LineaId, null), ProveedorId, CompradoEn),
                UltimoPrecio, CostoEstimado);
    }

    private record FilaRecibida(
        Guid ViajeId, Guid? EncargoId, Guid? LineaId, Guid? ProductoId, string Nombre, bool ParaLaTienda,
        decimal Cantidad, decimal? Costo, decimal PrecioDeVenta, decimal? PrecioAnterior, string? Referencia);

    private record FilaDeViaje(DateTime? CerradoEn, string? Visto);

    /// <summary>
    /// Lo apartado que vino en un Viaje cerrado, del más nuevo al más viejo. Lo que entró a Existencias al cancelarse no:
    /// su Costo es el de esa Entrada.
    /// </summary>
    private const string ApartadoEnViajes =
        """
        from viaje_linea v
        join viaje on viaje.negocio_id = v.negocio_id and viaje.id = v.viaje_id and viaje.cerrado_en is not null
        join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
        where v.negocio_id = @negocioId and v.estado = 'Comprado' and v.entrada_numero is null
          and l.estado in ('Tienda', 'Entregado') and l.entrada_numero is null
        """;

    public async Task<Guid?> ViajeAbierto(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await ViajeAbierto(conexion, null, negocioId);
    }

    private static Task<Guid?> ViajeAbierto(NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId) =>
        conexion.QuerySingleOrDefaultAsync<Guid?>(
            "select id from viaje where negocio_id = @negocioId and cerrado_en is null", new { negocioId }, transaccion);

    public async Task<PorLlegar> PorLlegar(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await ViajeAbierto(conexion, null, negocioId) is { } viajeId
            ? await LeerPorLlegar(conexion, null, negocioId, viajeId)
            : new(null, []);
    }

    private static async Task<PorLlegar> LeerPorLlegar(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid viajeId)
    {
        var filas = await conexion.QueryAsync<FilaPorLlegar>(
            """
            select v.encargo_id, v.linea_id, v.producto_id, coalesce(v.producto_id, l.producto_id) as del_producto,
              coalesce(l.descripcion, p.nombre) as nombre, coalesce(v.cantidad_comprada, l.cantidad) as cantidad,
              case when l.estado is null or l.estado = 'Cancelado' then coalesce(p.precio, l.precio) else l.precio end
                as precio_de_venta,
              v.proveedor_comprado_id as proveedor_id, v.precio as costo, l.estado,
              l.entrada_numero is not null as ya_entro, pp.ultimo_precio, l.costo_estimado, v.comprado_en
            from viaje_linea v
            left join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
            left join producto p on p.negocio_id = v.negocio_id and p.id = coalesce(v.producto_id, l.producto_id)
            left join producto_proveedor pp on pp.negocio_id = v.negocio_id and pp.producto_id = p.id
              and pp.proveedor_id = v.proveedor_comprado_id
            where v.negocio_id = @negocioId and v.viaje_id = @viajeId and v.estado = 'Comprado'
            order by nombre, v.encargo_id, v.linea_id, v.producto_id
            """, new { negocioId, viajeId }, transaccion);
        var seVen = await conexion.ExecuteScalarAsync<bool>(
            """
            select exists (select 1 from funcion_encendida where negocio_id = @negocioId and funcion = 'CodigosDelProveedor')
            """, new { negocioId }, transaccion);
        var confirmados = seVen ? await LeerConfirmados(conexion, transaccion, negocioId) : [];
        return new(viajeId, [.. filas.Select(f => f.Por(confirmados))]);
    }

    public async Task<ResultadoDeLlegada> CerrarViaje(
        Guid negocioId, Guid viajeId, string visto, DateOnly fecha, Guid usuarioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var llave = new { negocioId, viajeId };
        await BloquearInventario(conexion, transaccion, negocioId);
        var viaje = await conexion.QuerySingleOrDefaultAsync<FilaDeViaje>(
            "select cerrado_en, visto from viaje where negocio_id = @negocioId and id = @viajeId for update", llave, transaccion);
        if (viaje is null) return ResultadoDeLlegada.NoExiste;
        if (viaje.CerradoEn is not null)
            return viaje.Visto == visto ? ResultadoDeLlegada.Hecho : ResultadoDeLlegada.YaCerrado;
        await conexion.ExecuteAsync(
            """
            select 1 from encargo where negocio_id = @negocioId and id in (
              select encargo_id from viaje_linea where negocio_id = @negocioId and viaje_id = @viajeId)
            order by id for update
            """, llave, transaccion);

        var porLlegar = await LeerPorLlegar(conexion, transaccion, negocioId, viajeId);
        if (porLlegar.Huella != visto) return ResultadoDeLlegada.Cambio;
        if (porLlegar.Cosas.Count == 0) return ResultadoDeLlegada.NadaEnCamino;

        var llegada = Llegada.De(negocioId, porLlegar, fecha, usuarioId);
        foreach (var producto in llegada.Nuevos) await CrearProducto(conexion, transaccion, producto);
        if (llegada.Entrada is { } entrada && !await RegistrarEntrada(conexion, transaccion, entrada))
            throw new InvalidOperationException("Ya hay una Entrada con el id de este Viaje.");
        foreach (var cosa in llegada.DeEncargos)
            await Apartar(conexion, transaccion, negocioId, cosa, fecha);
        var numeros = llegada.AExistencias.Index().ToDictionary(c => c.Item.Cosa, c => c.Index + 1);
        await conexion.ExecuteAsync(
            """
            update viaje_linea set entrada_numero = @numero, recibida = @Cantidad, precio_de_venta = @PrecioDeVenta,
              precio_anterior = @PrecioAnterior, referencia = @referencia, entro_al_cancelar = exists (
                select 1 from encargo_linea l where l.negocio_id = @negocioId and l.encargo_id = @EncargoId and l.id = @LineaId
                  and l.estado = 'Cancelado' and l.entrada_numero is not null)
            where negocio_id = @negocioId and viaje_id = @viajeId and encargo_id is not distinct from @EncargoId
              and linea_id is not distinct from @LineaId and producto_id is not distinct from @ProductoId
            """,
            porLlegar.Cosas.Select(c => new
            {
                negocioId,
                viajeId,
                numero = numeros.TryGetValue(c.Cosa, out var numero) ? numero : (int?)null,
                c.Cantidad,
                c.PrecioDeVenta,
                c.PrecioAnterior,
                referencia = c.Referencia?.ToString(),
                c.Cosa.EncargoId,
                c.Cosa.LineaId,
                c.Cosa.ProductoId,
            }), transaccion);

        await AbrirElSiguiente(conexion, transaccion, negocioId, viajeId, visto, fecha);
        await transaccion.CommitAsync();
        return ResultadoDeLlegada.Hecho;
    }

    /// <summary>Con la fila del Encargo ya bloqueada.</summary>
    private static async Task Apartar(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId, CosaPorLlegar cosa, DateOnly fecha)
    {
        var (encargoId, lineaId) = (cosa.Cosa.EncargoId!.Value, cosa.Cosa.LineaId!.Value);
        if (cosa.Destino == Destino.Apartado) await MarcarLlego(conexion, transaccion, negocioId, encargoId, lineaId);
        if (cosa.Costo is { } costo && await conexion.QuerySingleOrDefaultAsync<(Guid, int)?>(
                """
                select c.id, l.entrada_numero from encargo_linea l
                join cancelacion c on c.negocio_id = l.negocio_id and c.encargo_id = l.encargo_id
                where l.negocio_id = @negocioId and l.encargo_id = @encargoId and l.id = @lineaId and l.entrada_numero is not null
                """, new { negocioId, encargoId, lineaId }, transaccion) is var (entradaId, numero))
            await CompletarCostoDeEntrada(conexion, transaccion, negocioId, entradaId, numero, costo);
        await conexion.ExecuteAsync(
            """
            update encargo_linea set costo = @Costo
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId and costo is null
            """, new { negocioId, encargoId, lineaId, cosa.Costo }, transaccion);
        if (cosa.ProductoId is { } productoId)
            await RecordarPrecio(conexion, transaccion, negocioId, productoId, cosa.ProveedorId, cosa.Costo, fecha);
    }

    private static async Task AbrirElSiguiente(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid viajeId, string visto, DateOnly fecha)
    {
        var (ahora, siguienteId) = (DateTime.UtcNow, Guid.NewGuid());
        await conexion.ExecuteAsync(
            """
            update viaje set cerrado_en = @ahora, visto = @visto, llego_el = @fecha
            where negocio_id = @negocioId and id = @viajeId
            """, new { negocioId, viajeId, ahora, visto, fecha }, transaccion);
        await conexion.ExecuteAsync(
            "insert into viaje (negocio_id, id, abierto_en) values (@negocioId, @siguienteId, @ahora)",
            new { negocioId, siguienteId, ahora }, transaccion);

        var lineas = await conexion.QueryAsync<FilaDelViaje, string?, bool, LineaDelViaje?>(
            $"""
            select {ColumnasDelViaje}, l.estado as de_encargo, exists (
                select 1 from proveedor_habitual h
                where h.negocio_id = v.negocio_id and h.producto_id = coalesce(v.producto_id, l.producto_id)) as tiene_habitual
            from viaje_linea v
            left join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
            where v.negocio_id = @negocioId and v.viaje_id = @viajeId
            """,
            (fila, deEncargo, tieneHabitual) => fila.Linea.ParaElSiguiente(
                deEncargo is null ? null : Enum.Parse<EstadoDeLinea>(deEncargo), tieneHabitual),
            new { negocioId, viajeId }, transaccion, splitOn: "de_encargo,tiene_habitual");
        foreach (var linea in lineas.OfType<LineaDelViaje>())
            await GuardarLinea(conexion, transaccion, negocioId, siguienteId, linea);
    }

    public async Task<IReadOnlyList<CosaRecibida>> Recibido(Guid negocioId, Guid viajeId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. (await LeerRecibido(conexion, negocioId, [viajeId]))[viajeId]];
    }

    /// <summary>Por Viaje.</summary>
    private static async Task<ILookup<Guid, CosaRecibida>> LeerRecibido(
        NpgsqlConnection conexion, Guid negocioId, Guid[] viajes) =>
        (await conexion.QueryAsync<FilaRecibida>(
            """
            select v.viaje_id, v.encargo_id, v.linea_id, v.producto_id, coalesce(l.descripcion, p.nombre) as nombre,
              v.entrada_numero is not null or v.entro_al_cancelar as para_la_tienda, v.recibida as cantidad, v.precio as costo, v.precio_de_venta,
              v.precio_anterior, v.referencia
            from viaje_linea v
            left join encargo_linea l on l.negocio_id = v.negocio_id and l.encargo_id = v.encargo_id and l.id = v.linea_id
            left join producto p on p.negocio_id = v.negocio_id and p.id = v.producto_id
            where v.negocio_id = @negocioId and v.viaje_id = any(@viajes) and v.recibida is not null
            order by nombre, v.encargo_id, v.linea_id, v.producto_id
            """, new { negocioId, viajes })).ToLookup(f => f.ViajeId, f => new CosaRecibida(
                new(f.EncargoId, f.LineaId, f.ProductoId), f.Nombre, f.ParaLaTienda, f.Cantidad, f.Costo, f.PrecioDeVenta,
                f.PrecioAnterior, f.Referencia is null ? null : Enum.Parse<Referencia>(f.Referencia)));

    public async Task<IReadOnlyList<SinCosto>> SinCosto(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var deEntradas = await conexion.QueryAsync<SinCosto>(
            """
            select e.id as entrada_id, l.numero, null::uuid as encargo_id, null::uuid as linea_id, p.nombre, l.cantidad,
              l.proveedor_id, e.fecha
            from entrada_linea l
            join entrada e on e.negocio_id = l.negocio_id and e.id = l.entrada_id
            join producto p on p.negocio_id = l.negocio_id and p.id = l.producto_id
            where l.negocio_id = @negocioId and l.costo is null
            order by e.orden, l.numero
            """, new { negocioId });
        var apartadas = await conexion.QueryAsync<SinCosto>(
            $"""
            select null::uuid as entrada_id, null::int as numero, v.encargo_id, v.linea_id, l.descripcion as nombre, l.cantidad,
              v.proveedor_comprado_id as proveedor_id, viaje.llego_el as fecha
            {ApartadoEnViajes} and l.costo is null
            order by viaje.cerrado_en desc, l.orden
            """, new { negocioId });
        return [.. deEntradas.Concat(apartadas.DistinctBy(l => (l.EncargoId, l.LineaId))).OrderBy(l => l.Fecha)];
    }

    public async Task<ResultadoDeCosto> CompletarCostoDeEntrada(Guid negocioId, Guid entradaId, int numero, decimal costo)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await BloquearInventario(conexion, transaccion, negocioId);
        var resultado = await CompletarCostoDeEntrada(conexion, transaccion, negocioId, entradaId, numero, costo);
        await transaccion.CommitAsync();
        return resultado;
    }

    /// <summary>Después de BloquearInventario.</summary>
    private static async Task<ResultadoDeCosto> CompletarCostoDeEntrada(NpgsqlConnection conexion, NpgsqlTransaction transaccion,
        Guid negocioId, Guid entradaId, int numero, decimal costo)
    {
        var llave = new { negocioId, entradaId, numero, costo };
        var (productoId, cantidad, guardado, proveedorId, fecha) =
            await conexion.QuerySingleOrDefaultAsync<(Guid?, decimal, decimal?, Guid?, DateOnly)>(
                """
                select l.producto_id, l.cantidad, l.costo, l.proveedor_id, e.fecha
                from entrada_linea l join entrada e on e.negocio_id = l.negocio_id and e.id = l.entrada_id
                where l.negocio_id = @negocioId and l.entrada_id = @entradaId and l.numero = @numero
                """, llave, transaccion);
        if (productoId is null) return ResultadoDeCosto.NoExiste;
        if (guardado is not null) return guardado == costo ? ResultadoDeCosto.Hecho : ResultadoDeCosto.YaTiene;

        await conexion.ExecuteAsync(
            """
            update entrada_linea set costo = @costo
            where negocio_id = @negocioId and entrada_id = @entradaId and numero = @numero;
            update viaje_linea set precio = @costo
            where negocio_id = @negocioId and viaje_id = @entradaId and entrada_numero = @numero
            """, llave, transaccion);
        if (await CompletarCostoDeCancelado(conexion, transaccion, negocioId, entradaId, numero, productoId.Value, costo))
            await CambiarExistencias(conexion, transaccion, negocioId, productoId.Value, e => e.Completar(cantidad, costo));
        await RecordarPrecio(conexion, transaccion, negocioId, productoId.Value, proveedorId, costo, fecha);
        return ResultadoDeCosto.Hecho;
    }

    public async Task<ResultadoDeCosto> CompletarCostoDeEncargo(Guid negocioId, Guid encargoId, Guid lineaId, decimal costo)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var llave = new { negocioId, encargoId, lineaId, costo };
        await BloquearInventario(conexion, transaccion, negocioId);
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @negocioId and id = @encargoId for update", llave, transaccion);
        var (viajeId, productoId, guardado, proveedorId, fecha) =
            await conexion.QueryFirstOrDefaultAsync<(Guid?, Guid?, decimal?, Guid?, DateOnly)>(
                $"""
                select v.viaje_id, l.producto_id, l.costo, v.proveedor_comprado_id, viaje.llego_el
                {ApartadoEnViajes} and v.encargo_id = @encargoId and v.linea_id = @lineaId
                order by viaje.cerrado_en desc
                """, llave, transaccion);
        if (viajeId is null) return ResultadoDeCosto.NoExiste;
        if (guardado is not null) return guardado == costo ? ResultadoDeCosto.Hecho : ResultadoDeCosto.YaTiene;

        await conexion.ExecuteAsync(
            """
            update encargo_linea set costo = @costo
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId;
            update viaje_linea set precio = @costo
            where negocio_id = @negocioId and viaje_id = @viajeId and encargo_id = @encargoId and linea_id = @lineaId
            """, new { negocioId, encargoId, lineaId, costo, viajeId }, transaccion);
        if (productoId is { } producto)
            await RecordarPrecio(conexion, transaccion, negocioId, producto, proveedorId, costo, fecha);
        await transaccion.CommitAsync();
        return ResultadoDeCosto.Hecho;
    }
}
