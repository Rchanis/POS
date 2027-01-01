using Npgsql;
using Pos.Repositorio;

namespace Pos.Pruebas;

/// <summary>Dónde guarda la capa de repositorios durante una clase de pruebas.</summary>
public interface IAlmacen
{
    /// <summary>Vacía: en memoria.</summary>
    string Conexion { get; }
    IRepositorio Repositorio { get; }
}

public class EnMemoria : IAlmacen
{
    public string Conexion => "";
    public IRepositorio Repositorio { get; } = new RepositorioEnMemoria();
}

/// <summary>Una base nueva por clase de pruebas, que se borra al final. Antes: tools/pg.sh.</summary>
public class EnPostgres : IAlmacen, IAsyncLifetime
{
    private static readonly string Servidor =
        Environment.GetEnvironmentVariable("POS_PRUEBAS_PG") ?? "Host=localhost;Port=54329;Username=pos;Database=pos";

    private readonly string _base = $"pos_prueba_{Guid.NewGuid():N}";
    private NpgsqlDataSource? _fuente;

    public string Conexion => new NpgsqlConnectionStringBuilder(Servidor) { Database = _base }.ConnectionString;
    public IRepositorio Repositorio => new RepositorioPostgres(_fuente!);

    public async Task InitializeAsync()
    {
        await EnServidor($"create database {_base}");
        _fuente = NpgsqlDataSource.Create(Conexion);
        await Esquema.Aplicar(_fuente);
    }

    public async Task DisposeAsync()
    {
        await _fuente!.DisposeAsync();
        await EnServidor($"drop database {_base} with (force)");
    }

    private static async Task EnServidor(string sql)
    {
        await using var fuente = NpgsqlDataSource.Create(Servidor);
        await using var orden = fuente.CreateCommand(sql);
        await orden.ExecuteNonQueryAsync();
    }
}
