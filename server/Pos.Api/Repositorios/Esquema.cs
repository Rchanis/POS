using Npgsql;

namespace Pos.Api.Repositorios;

/// <summary>
/// Migraciones del esquema en orden. Cada una se aplica una sola vez y nunca se edita: los cambios van en una nueva.
/// </summary>
internal static class Esquema
{
    private static readonly string[] Migraciones =
    [
        """
        CREATE TABLE negocios (
            id UUID PRIMARY KEY,
            nombre VARCHAR(200) NOT NULL
        );
        CREATE TABLE usuarios (
            id UUID PRIMARY KEY,
            negocio_id UUID NOT NULL REFERENCES negocios (id),
            nombre VARCHAR(200) NOT NULL,
            correo VARCHAR(320),
            hash_contrasena VARCHAR(500),
            rol VARCHAR(20) NOT NULL
        );
        CREATE TABLE sesiones (
            token VARCHAR(100) PRIMARY KEY,
            usuario_id UUID NOT NULL REFERENCES usuarios (id),
            negocio_id UUID NOT NULL REFERENCES negocios (id),
            rol VARCHAR(20) NOT NULL
        );
        """,
        """
        CREATE SEQUENCE marcas;
        CREATE TABLE productos (
            id UUID PRIMARY KEY,
            negocio_id UUID NOT NULL REFERENCES negocios (id),
            marca BIGINT NOT NULL,
            datos TEXT NOT NULL
        );
        CREATE INDEX productos_negocio_marca ON productos (negocio_id, marca);
        """,
        Coleccion("dispositivos"),
        "ALTER TABLE negocios ADD COLUMN regimen VARCHAR(30) NOT NULL DEFAULT 'General';",
        Coleccion("ventas") + Coleccion("turnos") + Coleccion("operaciones"),
        "ALTER TABLE negocios ADD COLUMN datos_fiscales TEXT;",
        "ALTER TABLE negocios ADD COLUMN configuracion TEXT;",
        Coleccion("unidades"),
        Coleccion("categorias"),
        Coleccion("movimientos") + Coleccion("entradas"),
        "ALTER TABLE usuarios ADD COLUMN hash_pin VARCHAR(500); ALTER TABLE usuarios ADD COLUMN activo BOOLEAN NOT NULL DEFAULT TRUE;",
        """
        ALTER TABLE usuarios ADD COLUMN titular BOOLEAN NOT NULL DEFAULT FALSE;
        UPDATE usuarios SET titular = TRUE WHERE id IN (SELECT DISTINCT ON (negocio_id) id FROM usuarios WHERE rol = 'Dueno' ORDER BY negocio_id, id);
        """ + Coleccion("invitaciones") + Coleccion("recuperaciones") + Coleccion("accesos_de_dueno"),
        Coleccion("clientes"),
        Coleccion("cuentas"),
        Coleccion("avisos"),
        Coleccion("conteos"),
        Coleccion("programaciones"),
        "ALTER TABLE negocios ADD COLUMN soporte TEXT;",
        Coleccion("notificaciones"),
    ];

    /// <summary>Tabla de una colección de documentos (ver ColeccionPostgres).</summary>
    private static string Coleccion(string tabla) => $"""
        CREATE TABLE {tabla} (
            id UUID PRIMARY KEY,
            negocio_id UUID NOT NULL REFERENCES negocios (id),
            marca BIGINT NOT NULL,
            datos TEXT NOT NULL
        );
        CREATE INDEX {tabla}_negocio_marca ON {tabla} (negocio_id, marca);
        """;

    public static void Aplicar(NpgsqlDataSource datos)
    {
        using var conexion = datos.OpenConnection();
        Ejecutar(conexion, null, "CREATE TABLE IF NOT EXISTS migraciones (numero INTEGER PRIMARY KEY)");
        for (var numero = 1; numero <= Migraciones.Length; numero++)
        {
            using var transaccion = conexion.BeginTransaction();
            using var existe = new NpgsqlCommand("SELECT COUNT(*) FROM migraciones WHERE numero = @n", conexion, transaccion);
            existe.Parameters.AddWithValue("n", numero);
            if ((long)existe.ExecuteScalar()! > 0) continue;
            Ejecutar(conexion, transaccion, Migraciones[numero - 1]);
            Ejecutar(conexion, transaccion, $"INSERT INTO migraciones (numero) VALUES ({numero})");
            transaccion.Commit();
        }
    }

    private static void Ejecutar(NpgsqlConnection conexion, NpgsqlTransaction? transaccion, string sql)
    {
        using var comando = new NpgsqlCommand(sql, conexion, transaccion);
        comando.ExecuteNonQuery();
    }
}
