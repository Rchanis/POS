using Dapper;
using Npgsql;

namespace Pos.Repositorio;

/// <summary>Versión PostgreSQL. Los enum se guardan como texto.</summary>
public partial class RepositorioPostgres(NpgsqlDataSource fuente) : IRepositorio
{
    // negocio_id se lee como NegocioId.
    static RepositorioPostgres() => DefaultTypeMap.MatchNamesWithUnderscores = true;

    public async Task CrearNegocio(Negocio negocio, IReadOnlyList<Usuario> usuarios)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        var creados = await conexion.ExecuteAsync(
            "insert into negocio (id, nombre) values (@Id, @Nombre) on conflict do nothing", negocio, transaccion);
        if (creados == 0) return;
        await conexion.ExecuteAsync(
            "insert into usuario (negocio_id, id, nombre, rol) values (@NegocioId, @Id, @Nombre, @Rol)",
            usuarios.Select(u => new { u.NegocioId, u.Id, u.Nombre, Rol = u.Rol.ToString() }), transaccion);
        await transaccion.CommitAsync();
    }

    public async Task<Negocio?> Negocio(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.QuerySingleOrDefaultAsync<Negocio>(
            "select id, nombre from negocio where id = @negocioId", new { negocioId });
    }

    public async Task<Usuario?> Usuario(Guid negocioId, Guid usuarioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return await conexion.QuerySingleOrDefaultAsync<Usuario>(
            "select negocio_id, id, nombre, rol from usuario where negocio_id = @negocioId and id = @usuarioId",
            new { negocioId, usuarioId });
    }

    public async Task<IReadOnlyList<Usuario>> Usuarios()
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        return [.. await conexion.QueryAsync<Usuario>(
            "select negocio_id, id, nombre, rol from usuario order by nombre")];
    }

    public async Task<IReadOnlyList<Funcion>> Funciones(Guid negocioId)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        var nombres = await conexion.QueryAsync<string>(
            "select funcion from funcion_encendida where negocio_id = @negocioId", new { negocioId });
        return [.. nombres.Select(Enum.Parse<Funcion>).Order()];
    }

    public async Task<bool> GuardarFuncion(Guid negocioId, Funcion funcion, bool encendida)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await using var transaccion = await conexion.BeginTransactionAsync();
        if (!encendida)
        {
            // Espera a lo que se está guardando y detiene a lo que viene (ver CrearEncargo y CambiarLista).
            await conexion.ExecuteAsync(
                "select 1 from negocio where id = @negocioId for update", new { negocioId }, transaccion);
            if (funcion == Funcion.Encargos
                && await conexion.ExecuteScalarAsync<int>(ContarAbiertos, new { negocioId }, transaccion) > 0) return false;
            if (funcion == Funcion.Compras
                && await conexion.ExecuteScalarAsync<int>(ContarCompradas, new { negocioId }, transaccion) > 0) return false;
        }
        await conexion.ExecuteAsync(
            encendida
                ? "insert into funcion_encendida (negocio_id, funcion) values (@negocioId, @funcion) on conflict do nothing"
                : "delete from funcion_encendida where negocio_id = @negocioId and funcion = @funcion",
            new { negocioId, funcion = funcion.ToString() }, transaccion);
        await transaccion.CommitAsync();
        return true;
    }
}
