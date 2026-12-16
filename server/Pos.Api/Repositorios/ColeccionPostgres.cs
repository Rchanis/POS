using Npgsql;

namespace Pos.Api.Repositorios;

/// <summary>
/// Colección en una tabla de PostgreSQL con columnas id, negocio_id, marca y datos (el documento como texto JSON).
/// La marca sale de la secuencia compartida <c>marcas</c>.
/// </summary>
internal sealed class ColeccionPostgres<T>(NpgsqlDataSource datos, string tabla) : IColeccion<T> where T : class, IDocumento
{
    public async Task Guardar(Guid negocioId, T documento)
    {
        await using var comando = datos.CreateCommand(
            $"INSERT INTO {tabla} (id, negocio_id, marca, datos) VALUES (@id, @negocio, nextval('marcas'), @datos) " +
            $"ON CONFLICT (id) DO UPDATE SET marca = nextval('marcas'), datos = @datos WHERE {tabla}.negocio_id = @negocio");
        comando.Parameters.AddWithValue("id", documento.Id);
        comando.Parameters.AddWithValue("negocio", negocioId);
        comando.Parameters.AddWithValue("datos", Json.Escribir(documento));
        await comando.ExecuteNonQueryAsync();
    }

    public async Task BorrarTodo(Guid negocioId)
    {
        await using var comando = datos.CreateCommand($"DELETE FROM {tabla} WHERE negocio_id = @negocio");
        comando.Parameters.AddWithValue("negocio", negocioId);
        await comando.ExecuteNonQueryAsync();
    }

    public async Task<T?> Obtener(Guid negocioId, Guid id)
    {
        var filas = await Leer($"SELECT datos, marca FROM {tabla} WHERE negocio_id = @negocio AND id = @id",
            ("negocio", negocioId), ("id", id));
        return filas.Count == 0 ? null : filas[0].Documento;
    }

    public async Task<IReadOnlyList<T>> Todos(Guid negocioId) =>
        (await Leer($"SELECT datos, marca FROM {tabla} WHERE negocio_id = @negocio ORDER BY marca", ("negocio", negocioId)))
        .Select(f => f.Documento).ToList();

    public async Task<Cambios<T>> CambiosDesde(Guid negocioId, long marca)
    {
        var filas = await Leer($"SELECT datos, marca FROM {tabla} WHERE negocio_id = @negocio AND marca > @marca ORDER BY marca",
            ("negocio", negocioId), ("marca", marca));
        return new Cambios<T>(filas.Select(f => f.Documento).ToList(), filas.Count == 0 ? marca : filas[^1].Marca);
    }

    private async Task<List<(T Documento, long Marca)>> Leer(string sql, params (string Nombre, object Valor)[] parametros)
    {
        await using var comando = datos.CreateCommand(sql);
        foreach (var (nombre, valor) in parametros) comando.Parameters.AddWithValue(nombre, valor);
        await using var lector = await comando.ExecuteReaderAsync();
        var filas = new List<(T, long)>();
        while (await lector.ReadAsync()) filas.Add((Json.Leer<T>(lector.GetString(0)), lector.GetInt64(1)));
        return filas;
    }
}
