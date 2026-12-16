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
        Invitaciones = new ColeccionPostgres<Invitacion>(datos, "invitaciones");
        Recuperaciones = new ColeccionPostgres<Recuperacion>(datos, "recuperaciones");
        AccesosDeDueno = new ColeccionPostgres<AccesoDeDueno>(datos, "accesos_de_dueno");
        Clientes = new ColeccionPostgres<Cliente>(datos, "clientes");
        Cuentas = new ColeccionPostgres<MovimientoDeCuenta>(datos, "cuentas");
        Avisos = new ColeccionPostgres<AvisoGuardado>(datos, "avisos");
        Conteos = new ColeccionPostgres<Conteo>(datos, "conteos");
        Programaciones = new ColeccionPostgres<ProgramacionDeConteo>(datos, "programaciones");
        Notificaciones = new ColeccionPostgres<Notificaciones.DispositivoDeNotificacion>(datos, "notificaciones");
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
    public IColeccion<Invitacion> Invitaciones { get; }
    public IColeccion<Recuperacion> Recuperaciones { get; }
    public IColeccion<AccesoDeDueno> AccesosDeDueno { get; }
    public IColeccion<Cliente> Clientes { get; }
    public IColeccion<MovimientoDeCuenta> Cuentas { get; }
    public IColeccion<AvisoGuardado> Avisos { get; }
    public IColeccion<Conteo> Conteos { get; }
    public IColeccion<ProgramacionDeConteo> Programaciones { get; }
    public IColeccion<Notificaciones.DispositivoDeNotificacion> Notificaciones { get; }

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
            "INSERT INTO negocios (id, nombre, regimen, datos_fiscales, configuracion, soporte) VALUES (@id, @nombre, @regimen, @datos, @configuracion, @soporte)",
            ParametrosDe(negocio));

    async Task INegocios.Actualizar(Negocio negocio) =>
        await Ejecutar(
            "UPDATE negocios SET nombre = @nombre, regimen = @regimen, datos_fiscales = @datos, configuracion = @configuracion, soporte = @soporte WHERE id = @id",
            ParametrosDe(negocio));

    private static (string, object?)[] ParametrosDe(Negocio negocio) =>
    [
        ("id", negocio.Id), ("nombre", negocio.Nombre), ("regimen", negocio.Regimen.ToString()),
        ("datos", negocio.DatosFiscales is null ? null : Json.Escribir(negocio.DatosFiscales)),
        ("configuracion", Json.Escribir(negocio.Configuracion)),
        ("soporte", Json.Escribir(negocio.Soporte)),
    ];

    private const string ColumnasNegocio = "id, nombre, regimen, datos_fiscales, configuracion, soporte";

    private static Negocio LeerNegocio(NpgsqlDataReader l) =>
        new(l.GetGuid(0), l.GetString(1), Enum.Parse<Regimen>(l.GetString(2)))
        {
            DatosFiscales = l.IsDBNull(3) ? null : Json.Leer<DatosFiscales>(l.GetString(3)),
            Configuracion = l.IsDBNull(4) ? new Configuracion() : Json.Leer<Configuracion>(l.GetString(4)),
            Soporte = l.IsDBNull(5) ? new DatosDeSoporte() : Json.Leer<DatosDeSoporte>(l.GetString(5)),
        };

    async Task<Negocio?> INegocios.Obtener(Guid id) =>
        await Uno($"SELECT {ColumnasNegocio} FROM negocios WHERE id = @id", LeerNegocio, ("id", id));

    async Task<IReadOnlyList<Negocio>> INegocios.Todos() =>
        await Varios($"SELECT {ColumnasNegocio} FROM negocios ORDER BY nombre", LeerNegocio);

    private const string ColumnasUsuario = "id, negocio_id, nombre, correo, hash_contrasena, rol, hash_pin, activo, titular";

    private static Usuario LeerUsuario(NpgsqlDataReader l) =>
        new(l.GetGuid(0), l.GetGuid(1), l.GetString(2), l.IsDBNull(3) ? null : l.GetString(3), l.IsDBNull(4) ? null : l.GetString(4),
            Enum.Parse<Rol>(l.GetString(5)))
        {
            HashPin = l.IsDBNull(6) ? null : l.GetString(6),
            Activo = l.GetBoolean(7),
            Titular = l.GetBoolean(8),
        };

    private static (string, object?)[] ParametrosDe(Usuario u) =>
    [
        ("id", u.Id), ("negocio", u.NegocioId), ("nombre", u.Nombre), ("correo", u.Correo), ("hash", u.HashContrasena),
        ("rol", u.Rol.ToString()), ("pin", u.HashPin), ("activo", u.Activo), ("titular", u.Titular),
    ];

    async Task IUsuarios.Crear(Usuario u) =>
        await Ejecutar(
            $"INSERT INTO usuarios ({ColumnasUsuario}) VALUES (@id, @negocio, @nombre, @correo, @hash, @rol, @pin, @activo, @titular)",
            ParametrosDe(u));

    async Task IUsuarios.Actualizar(Usuario u) =>
        await Ejecutar(
            "UPDATE usuarios SET nombre = @nombre, correo = @correo, hash_contrasena = @hash, rol = @rol, hash_pin = @pin, activo = @activo, titular = @titular " +
            "WHERE id = @id AND negocio_id = @negocio",
            ParametrosDe(u));

    async Task<Usuario?> IUsuarios.BuscarPorCorreo(string correo) =>
        await Uno($"SELECT {ColumnasUsuario} FROM usuarios WHERE LOWER(correo) = LOWER(@correo)", LeerUsuario, ("correo", correo));

    async Task<Usuario?> IUsuarios.Obtener(Guid id) =>
        await Uno($"SELECT {ColumnasUsuario} FROM usuarios WHERE id = @id", LeerUsuario, ("id", id));

    async Task<IReadOnlyList<Usuario>> IUsuarios.Todos(Guid negocioId) =>
        await Varios($"SELECT {ColumnasUsuario} FROM usuarios WHERE negocio_id = @negocio ORDER BY nombre", LeerUsuario, ("negocio", negocioId));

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

    private async Task<IReadOnlyList<T>> Varios<T>(string sql, Func<NpgsqlDataReader, T> leer, params (string Nombre, object? Valor)[] parametros)
    {
        await using var comando = Comando(sql, parametros);
        await using var lector = await comando.ExecuteReaderAsync();
        var filas = new List<T>();
        while (await lector.ReadAsync()) filas.Add(leer(lector));
        return filas;
    }

    private NpgsqlCommand Comando(string sql, (string Nombre, object? Valor)[] parametros)
    {
        var comando = _datos.CreateCommand(sql);
        foreach (var (nombre, valor) in parametros)
            comando.Parameters.AddWithValue(nombre, valor ?? DBNull.Value);
        return comando;
    }
}
