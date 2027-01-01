using Dapper;
using Npgsql;

namespace Pos.Repositorio;

/// <summary>
/// Aplica una sola vez cada archivo de Esquema/, por orden de nombre. Un ticket agrega el suyo con su número
/// (02-encargos.sql) y no cambia uno ya aplicado.
/// </summary>
public static class Esquema
{
    public static async Task Aplicar(NpgsqlDataSource fuente)
    {
        await using var conexion = await fuente.OpenConnectionAsync();
        await conexion.ExecuteAsync("create table if not exists esquema_aplicado (archivo text primary key)");
        var aplicados = (await conexion.QueryAsync<string>("select archivo from esquema_aplicado")).ToHashSet();

        var ensamblado = typeof(Esquema).Assembly;
        foreach (var archivo in ensamblado.GetManifestResourceNames()
                     .Where(n => n.EndsWith(".sql") && !aplicados.Contains(n)).Order(StringComparer.Ordinal))
        {
            using var lector = new StreamReader(ensamblado.GetManifestResourceStream(archivo)!);
            await using var transaccion = await conexion.BeginTransactionAsync();
            await conexion.ExecuteAsync(await lector.ReadToEndAsync(), transaction: transaccion);
            await conexion.ExecuteAsync(
                "insert into esquema_aplicado (archivo) values (@archivo)", new { archivo }, transaccion);
            await transaccion.CommitAsync();
        }
    }
}
