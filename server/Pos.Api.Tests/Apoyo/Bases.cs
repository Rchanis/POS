using Npgsql;

namespace Pos.Api.Tests.Apoyo;

/// <summary>
/// Las dos versiones de la capa de repositorios contra las que corre cada prueba (ADR 0002).
/// </summary>
public static class Bases
{
    public const string Memoria = "memoria";
    public const string Postgres = "postgres";

    public static TheoryData<string> Todas => new() { Memoria, Postgres };

    /// <summary>
    /// Conexión a la base de pruebas. CI la pasa en POS_TEST_POSTGRES; en local usa el PostgreSQL del README.
    /// </summary>
    public static string ConexionPostgres =>
        Environment.GetEnvironmentVariable("POS_TEST_POSTGRES")
        ?? "Host=localhost;Username=postgres;Password=postgres;Database=pos_test";

    /// <summary>
    /// Cada prueba usa un esquema nuevo para no pisarse con las demás.
    /// </summary>
    public static string NuevoEsquemaPostgres()
    {
        var esquema = "t_" + Guid.NewGuid().ToString("N");
        using var conexion = new NpgsqlConnection(ConexionPostgres);
        conexion.Open();
        using var comando = new NpgsqlCommand($"CREATE SCHEMA {esquema}", conexion);
        comando.ExecuteNonQuery();
        // Sin pool: cada prueba usa su propio esquema, y un pool por esquema agota las conexiones del servidor.
        return new NpgsqlConnectionStringBuilder(ConexionPostgres) { SearchPath = esquema, Pooling = false }.ConnectionString;
    }
}
