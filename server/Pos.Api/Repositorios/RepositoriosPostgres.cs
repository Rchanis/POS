using Npgsql;
using Pos.Api.Dominio;

namespace Pos.Api.Repositorios;

/// <summary>
/// Versión PostgreSQL de la capa de repositorios. Solo SQL relacional estándar, para poder cambiar de base (ADR 0002).
/// </summary>
public sealed class RepositoriosPostgres : IRepositorios, INegocios, IUsuarios, ISesiones
{
    private readonly NpgsqlDataSource _datos;

    private RepositoriosPostgres(NpgsqlDataSource datos)
    {
        _datos = datos;
        Productos = new ColeccionPostgres<Producto>(datos, "productos");
        Dispositivos = new ColeccionPostgres<Dispositivo>(datos, "dispositivos");
        Ventas = new ColeccionPostgres<Venta>(datos, "ventas");
        Turnos = new ColeccionPostgres<Turno>(datos, "turnos");
        Unidades = new ColeccionPostgres<UnidadPropia>(datos, "unidades");
        Categorias = new ColeccionPostgres<Categoria>(datos, "categorias");
        Movimientos = new ColeccionPostgres<MovimientoInventario>(datos, "movimientos");
        Entradas = new ColeccionPostgres<Entrada>(datos, "entradas");
        Operaciones = new ColeccionPostgres<OperacionRecibida>(datos, "operaciones");
    }

    public IColeccion<Producto> Productos { get; }
    public IColeccion<Dispositivo> Dispositivos { get; }
    public IColeccion<Venta> Ventas { get; }
    public IColeccion<Turno> Turnos { get; }
    public IColeccion<OperacionRecibida> Operaciones { get; }
    public IColeccion<UnidadPropia> Unidades { get; }
    public IColeccion<Categoria> Categorias { get; }
    public IColeccion<MovimientoInventario> Movimientos { get; }
    public IColeccion<Entrada> Entradas { get; }

    /// <summary>Abre la base y aplica el esquema que falte.</summary>
    public static RepositoriosPostgres Abrir(string conexion)
    {
        var datos = NpgsqlDataSource.Create(conexion);
        Esquema.Aplicar(datos);
        return new RepositoriosPostgres(datos);
    }

    public INegocios Negocios => this;
    public IUsuarios Usuarios => this;
    public ISesiones Sesiones => this;

    async Task INegocios.Crear(Negocio negocio) =>
        await Ejecutar(
            "INSERT INTO negocios (id, nombre, regimen, datos_fiscales, configuracion) VALUES (@id, @nombre, @regimen, @datos, @configuracion)",
            ParametrosDe(negocio));

    async Task INegocios.Actualizar(Negocio negocio) =>
        await Ejecutar(
            "UPDATE negocios SET nombre = @nombre, regimen = @regimen, datos_fiscales = @datos, configuracion = @configuracion WHERE id = @id",
            ParametrosDe(negocio));

    private static (string, object?)[] ParametrosDe(Negocio negocio) =>
    [
        ("id", negocio.Id), ("nombre", negocio.Nombre), ("regimen", negocio.Regimen.ToString()),
        ("datos", negocio.DatosFiscales is null ? null : Json.Escribir(negocio.DatosFiscales)),
        ("configuracion", Json.Escribir(negocio.Configuracion)),
    ];

    async Task<Negocio?> INegocios.Obtener(Guid id) =>
        await Uno("SELECT id, nombre, regimen, datos_fiscales, configuracion FROM negocios WHERE id = @id",
            l => new Negocio(l.GetGuid(0), l.GetString(1), Enum.Parse<Regimen>(l.GetString(2)))
            {
                DatosFiscales = l.IsDBNull(3) ? null : Json.Leer<DatosFiscales>(l.GetString(3)),
                Configuracion = l.IsDBNull(4) ? new Configuracion() : Json.Leer<Configuracion>(l.GetString(4)),
            }, ("id", id));

    async Task IUsuarios.Crear(Usuario u) =>
        await Ejecutar(
            "INSERT INTO usuarios (id, negocio_id, nombre, correo, hash_contrasena, rol) VALUES (@id, @negocio, @nombre, @correo, @hash, @rol)",
            ("id", u.Id), ("negocio", u.NegocioId), ("nombre", u.Nombre), ("correo", u.Correo),
            ("hash", u.HashContrasena), ("rol", u.Rol.ToString()));

    async Task<Usuario?> IUsuarios.BuscarPorCorreo(string correo) =>
        await Uno(
            "SELECT id, negocio_id, nombre, correo, hash_contrasena, rol FROM usuarios WHERE LOWER(correo) = LOWER(@correo)",
            l => new Usuario(l.GetGuid(0), l.GetGuid(1), l.GetString(2), l.GetString(3), l.GetString(4), Enum.Parse<Rol>(l.GetString(5))),
            ("correo", correo));

    async Task<Usuario?> IUsuarios.Obtener(Guid id) =>
        await Uno(
            "SELECT id, negocio_id, nombre, correo, hash_contrasena, rol FROM usuarios WHERE id = @id",
            l => new Usuario(l.GetGuid(0), l.GetGuid(1), l.GetString(2), l.GetString(3), l.GetString(4), Enum.Parse<Rol>(l.GetString(5))),
            ("id", id));

    async Task ISesiones.Crear(Sesion s) =>
        await Ejecutar("INSERT INTO sesiones (token, usuario_id, negocio_id, rol) VALUES (@token, @usuario, @negocio, @rol)",
            ("token", s.Token), ("usuario", s.UsuarioId), ("negocio", s.NegocioId), ("rol", s.Rol.ToString()));

    async Task<Sesion?> ISesiones.Obtener(string token) =>
        await Uno("SELECT token, usuario_id, negocio_id, rol FROM sesiones WHERE token = @token",
            l => new Sesion(l.GetString(0), l.GetGuid(1), l.GetGuid(2), Enum.Parse<Rol>(l.GetString(3))), ("token", token));

    private async Task Ejecutar(string sql, params (string Nombre, object? Valor)[] parametros)
    {
        await using var comando = Comando(sql, parametros);
        await comando.ExecuteNonQueryAsync();
    }

    private async Task<T?> Uno<T>(string sql, Func<NpgsqlDataReader, T> leer, params (string Nombre, object? Valor)[] parametros)
        where T : class
    {
        await using var comando = Comando(sql, parametros);
        await using var lector = await comando.ExecuteReaderAsync();
        return await lector.ReadAsync() ? leer(lector) : null;
    }

    private NpgsqlCommand Comando(string sql, (string Nombre, object? Valor)[] parametros)
    {
        var comando = _datos.CreateCommand(sql);
        foreach (var (nombre, valor) in parametros)
            comando.Parameters.AddWithValue(nombre, valor ?? DBNull.Value);
        return comando;
    }
}
