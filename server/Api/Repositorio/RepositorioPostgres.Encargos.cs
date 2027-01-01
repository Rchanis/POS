using Dapper;
using Npgsql;

namespace Pos.Repositorio;

public partial class RepositorioPostgres
{
    private const string ContarAbiertos =
        """
        select count(distinct encargo_id)::int from encargo_linea
        where negocio_id = @negocioId and estado not in ('Entregado', 'Cancelado')
        """;

    private record FilaDeEncargo(Guid Id, Guid ClienteId, string? Nota, Guid AnotadoPor, DateTime AnotadoEn);

    private record FilaDeLineaDeEncargo(
        Guid EncargoId, Guid Id, Guid? ProductoId, string Descripcion, decimal Cantidad, decimal Precio,
        decimal? CostoEstimado, string? Enlace, Guid? FotoId, string Estado, decimal? Costo,
        int? EntradaNumero);

    private record FilaDeCambio(Guid EncargoId, Guid LineaId, string Usuario, DateTime En, decimal Antes, decimal Despues);

    public async Task<Cliente> CrearCliente(Cliente cliente, bool aunqueSeRepita)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // De uno en uno por Negocio, para que dos no registren el mismo teléfono a la vez.
        await conexion.ExecuteAsync(
            "select 1 from negocio where id = @NegocioId for no key update", cliente, transaccion);
        var guardado = await conexion.QueryFirstOrDefaultAsync<Guid?>(
            """
            select id from cliente
            where negocio_id = @NegocioId and (id = @Id or (telefono_clave = @TelefonoClave and not @aunqueSeRepita))
            order by id = @Id desc
            """,
            new { cliente.NegocioId, cliente.Id, cliente.TelefonoClave, aunqueSeRepita }, transaccion);
        if (guardado is not null)
            return (await LeerClientes(conexion, transaccion, cliente.NegocioId, guardado)).Single();
        await conexion.ExecuteAsync(
            """
            insert into cliente (negocio_id, id, nombre, telefono, telefono_clave)
            values (@NegocioId, @Id, @Nombre, @Telefono, @TelefonoClave)
            """, cliente, transaccion);
        await transaccion.CommitAsync();
        return cliente;
    }

    public async Task<IReadOnlyList<Cliente>> Clientes(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. (await LeerClientes(conexion, null, negocioId, null)).OrderBy(c => c.Nombre, StringComparer.Ordinal)];
    }

    public async Task GuardarFoto(Foto foto)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            """
            insert into foto (negocio_id, id, tipo, datos) values (@NegocioId, @Id, @Tipo, @Datos)
            on conflict do nothing
            """, foto);
    }

    public async Task<Foto?> Foto(Guid negocioId, Guid fotoId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.QuerySingleOrDefaultAsync<Foto>(
            "select negocio_id, id, tipo, datos from foto where negocio_id = @negocioId and id = @fotoId",
            new { negocioId, fotoId });
    }

    public async Task<bool> CrearEncargo(Encargo encargo, bool soloSiEstaEncendida)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        // Choca con el "for update" de GuardarFuncion al apagar: o esto se guarda antes, o ve la Función apagada.
        await conexion.ExecuteAsync(
            "select 1 from negocio where id = @NegocioId for key share", encargo, transaccion);
        if (soloSiEstaEncendida && !await conexion.ExecuteScalarAsync<bool>(
                """
                select exists (select 1 from funcion_encendida where negocio_id = @NegocioId and funcion = 'Encargos')
                    or exists (select 1 from encargo where negocio_id = @NegocioId and id = @Id)
                """, encargo, transaccion)) return false;
        var creados = await conexion.ExecuteAsync(
            """
            insert into encargo (negocio_id, id, cliente_id, nota, anotado_por, anotado_en)
            values (@NegocioId, @Id, @ClienteId, @Nota, @AnotadoPor, @AnotadoEn)
            on conflict do nothing
            """, encargo, transaccion);
        if (creados == 0) return true;
        await conexion.ExecuteAsync(
            """
            insert into encargo_linea (negocio_id, encargo_id, id, orden, producto_id, descripcion, cantidad, precio,
              costo_estimado, enlace, foto_id, estado)
            values (@NegocioId, @EncargoId, @Id, @Orden, @ProductoId, @Descripcion, @Cantidad, @Precio,
              @CostoEstimado, @Enlace, @FotoId, @Estado)
            """,
            encargo.Lineas.Select((l, orden) => new
            {
                encargo.NegocioId,
                EncargoId = encargo.Id,
                l.Id,
                Orden = orden,
                l.ProductoId,
                l.Descripcion,
                l.Cantidad,
                l.Precio,
                l.CostoEstimado,
                l.Enlace,
                l.FotoId,
                Estado = l.Estado.ToString(),
            }), transaccion);
        await GuardarCodigosDeLineas(conexion, transaccion, encargo.NegocioId, encargo.Lineas.SelectMany(l =>
            l.Codigos.Select(c => new FilaDeCodigoDeLinea(encargo.Id, l.Id, c.ProveedorId, c.Codigo))));
        await transaccion.CommitAsync();
        return true;
    }

    public async Task<IReadOnlyList<Encargo>> Encargos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await LeerEncargos(conexion, null, negocioId, null);
    }

    /// <summary>Uno, o todos sin <paramref name="encargoId"/>. Dentro de una transacción, para decidir con él bloqueado.</summary>
    private static async Task<IReadOnlyList<Encargo>> LeerEncargos(
        NpgsqlConnection conexion, NpgsqlTransaction? transaccion, Guid negocioId, Guid? encargoId)
    {
        var cuales = new { negocioId, encargoId };
        var encargos = await conexion.QueryAsync<FilaDeEncargo>(
            """
            select id, cliente_id, nota, anotado_por, anotado_en from encargo
            where negocio_id = @negocioId and (@encargoId::uuid is null or id = @encargoId) order by anotado_en desc
            """, cuales, transaccion);
        var lineas = (await conexion.QueryAsync<FilaDeLineaDeEncargo>(
            """
            select encargo_id, id, producto_id, descripcion, cantidad, precio, costo_estimado, enlace, foto_id, estado,
              costo, entrada_numero
            from encargo_linea
            where negocio_id = @negocioId and (@encargoId::uuid is null or encargo_id = @encargoId) order by orden
            """, cuales, transaccion)).ToLookup(l => l.EncargoId);
        var cambios = (await conexion.QueryAsync<FilaDeCambio>(
            """
            select c.encargo_id, c.linea_id, u.nombre as usuario, c.en, c.antes, c.despues
            from encargo_cambio_de_precio c
            join usuario u on u.negocio_id = c.negocio_id and u.id = c.usuario_id
            where c.negocio_id = @negocioId and (@encargoId::uuid is null or c.encargo_id = @encargoId) order by c.numero
            """, cuales, transaccion)).ToLookup(c => (c.EncargoId, c.LineaId));
        var anticipos = await LeerAnticipos(conexion, transaccion, negocioId, encargoId);
        var ventas = await LeerVentas(conexion, transaccion, negocioId, encargoId);
        var devueltos = await LeerDevueltos(conexion, transaccion, negocioId, encargoId);
        var cancelaciones = await LeerCancelaciones(conexion, transaccion, negocioId, encargoId);
        var codigos = await LeerCodigosDeLineas(conexion, transaccion, negocioId, encargoId);

        return
        [
            .. encargos.Select(e => new Encargo(negocioId, e.Id, e.ClienteId, e.Nota, e.AnotadoPor, e.AnotadoEn,
            [
                .. lineas[e.Id].Select(l => new LineaDeEncargo(
                    l.Id, l.ProductoId, l.Descripcion, l.Cantidad, l.Precio, l.CostoEstimado, l.Enlace, l.FotoId,
                    Enum.Parse<EstadoDeLinea>(l.Estado))
                {
                    Costo = l.Costo,
                    EntradaNumero = l.EntradaNumero,
                    Cambios = [.. cambios[(e.Id, l.Id)].Select(c => new CambioDePrecio(c.Usuario, c.En, c.Antes, c.Despues))],
                    Codigos = codigos.Contains((e.Id, l.Id)) ? [.. codigos[(e.Id, l.Id)]] : [],
                }),
            ])
            {
                Anticipos = [.. anticipos[e.Id]],
                Ventas = [.. ventas[e.Id]],
                Devueltos = [.. devueltos[e.Id]],
                Cancelacion = cancelaciones.GetValueOrDefault(e.Id),
            }),
        ];
    }

    public async Task<int> EncargosAbiertos(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteScalarAsync<int>(ContarAbiertos, new { negocioId });
    }

    public async Task<ResultadoDePrecio> CambiarPrecio(
        Guid negocioId, Guid encargoId, Guid lineaId, decimal precio, decimal? antes, Guid usuarioId, DateTime en)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var datos = new { negocioId, encargoId, lineaId, precio, usuarioId, en };
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @negocioId and id = @encargoId for update", datos, transaccion);
        var actual = await conexion.ExecuteScalarAsync<decimal?>(
            """
            select precio from encargo_linea
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId
              and estado not in ('Entregado', 'Cancelado')
            """, datos, transaccion);
        if (actual is null) return ResultadoDePrecio.LineaCerrada;
        if (actual == precio) return ResultadoDePrecio.Hecho;
        if (antes is not null && antes != actual) return ResultadoDePrecio.YaCambio;
        await conexion.ExecuteAsync(
            """
            insert into encargo_cambio_de_precio (negocio_id, encargo_id, linea_id, usuario_id, en, antes, despues)
            select negocio_id, encargo_id, id, @usuarioId, @en, precio, @precio from encargo_linea
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId
            """, datos, transaccion);
        await conexion.ExecuteAsync(
            """
            update encargo_linea set precio = @precio
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId
            """, datos, transaccion);
        await transaccion.CommitAsync();
        return ResultadoDePrecio.Hecho;
    }

    public async Task<bool> MarcarLlego(Guid negocioId, Guid encargoId, Guid lineaId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        await conexion.ExecuteAsync(
            "select 1 from encargo where negocio_id = @negocioId and id = @encargoId for update",
            new { negocioId, encargoId }, transaccion);
        var marcada = await MarcarLlego(conexion, transaccion, negocioId, encargoId, lineaId);
        await transaccion.CommitAsync();
        return marcada;
    }

    /// <summary>Con la fila del Encargo ya bloqueada.</summary>
    private static async Task<bool> MarcarLlego(
        NpgsqlConnection conexion, NpgsqlTransaction transaccion, Guid negocioId, Guid encargoId, Guid lineaId) =>
        await conexion.ExecuteAsync(
            """
            update encargo_linea set estado = 'Tienda'
            where negocio_id = @negocioId and encargo_id = @encargoId and id = @lineaId
              and estado not in ('Entregado', 'Cancelado')
            """, new { negocioId, encargoId, lineaId }, transaccion) > 0;

    public async Task<decimal> PorcentajeSugerido(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.ExecuteScalarAsync<decimal>(
            "select porcentaje_sugerido from negocio where id = @negocioId", new { negocioId });
    }

    public async Task GuardarPorcentajeSugerido(Guid negocioId, decimal porcentaje)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync(
            "update negocio set porcentaje_sugerido = @porcentaje where id = @negocioId", new { negocioId, porcentaje });
    }
}
