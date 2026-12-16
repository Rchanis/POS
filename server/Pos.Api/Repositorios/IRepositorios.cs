using Pos.Api.Dominio;

namespace Pos.Api.Repositorios;

/// <summary>
/// La capa de repositorios (ADR 0002). Las reglas del negocio dependen de esta interfaz, nunca de la base.
/// Cada versión (en memoria, PostgreSQL) pasa la misma batería de pruebas.
/// </summary>
public interface IRepositorios
{
    INegocios Negocios { get; }
    IUsuarios Usuarios { get; }
    ISesiones Sesiones { get; }
    IColeccion<Producto> Productos { get; }
    IColeccion<Dispositivo> Dispositivos { get; }
    IColeccion<Venta> Ventas { get; }
    IColeccion<Turno> Turnos { get; }
    IColeccion<OperacionRecibida> Operaciones { get; }
    IColeccion<UnidadPropia> Unidades { get; }
    IColeccion<Categoria> Categorias { get; }
    IColeccion<MovimientoInventario> Movimientos { get; }
    IColeccion<Entrada> Entradas { get; }
    IColeccion<Invitacion> Invitaciones { get; }
    IColeccion<Recuperacion> Recuperaciones { get; }
    IColeccion<AccesoDeDueno> AccesosDeDueno { get; }
    IColeccion<Cliente> Clientes { get; }
    IColeccion<MovimientoDeCuenta> Cuentas { get; }
    IColeccion<AvisoGuardado> Avisos { get; }
    IColeccion<Conteo> Conteos { get; }
    IColeccion<ProgramacionDeConteo> Programaciones { get; }
    IColeccion<Notificaciones.DispositivoDeNotificacion> Notificaciones { get; }
}

public interface INegocios
{
    Task Crear(Negocio negocio);
    Task<Negocio?> Obtener(Guid id);
    Task Actualizar(Negocio negocio);
    Task<IReadOnlyList<Negocio>> Todos();
}

public interface IUsuarios
{
    Task Crear(Usuario usuario);
    Task<Usuario?> BuscarPorCorreo(string correo);
    Task<Usuario?> Obtener(Guid id);
    Task<IReadOnlyList<Usuario>> Todos(Guid negocioId);
    Task Actualizar(Usuario usuario);
}

public interface ISesiones
{
    Task Crear(Sesion sesion);
    Task<Sesion?> Obtener(string token);
}
