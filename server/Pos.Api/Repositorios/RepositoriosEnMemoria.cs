using System.Collections.Concurrent;
using Pos.Api.Dominio;

namespace Pos.Api.Repositorios;

/// <summary>Versión en memoria de la capa de repositorios, para pruebas y para levantar la API sin base.</summary>
public sealed class RepositoriosEnMemoria : IRepositorios, INegocios, IUsuarios, ISesiones
{
    private readonly ConcurrentDictionary<Guid, Negocio> _negocios = new();
    private readonly ConcurrentDictionary<Guid, Usuario> _usuarios = new();
    private readonly ConcurrentDictionary<string, Sesion> _sesiones = new();
    private long _marca;

    public RepositoriosEnMemoria()
    {
        Productos = Coleccion<Producto>();
        Dispositivos = Coleccion<Dispositivo>();
        Ventas = Coleccion<Venta>();
        Turnos = Coleccion<Turno>();
        Unidades = Coleccion<UnidadPropia>();
        Categorias = Coleccion<Categoria>();
        Movimientos = Coleccion<MovimientoInventario>();
        Entradas = Coleccion<Entrada>();
        Invitaciones = Coleccion<Invitacion>();
        Recuperaciones = Coleccion<Recuperacion>();
        AccesosDeDueno = Coleccion<AccesoDeDueno>();
        Clientes = Coleccion<Cliente>();
        Cuentas = Coleccion<MovimientoDeCuenta>();
        Avisos = Coleccion<AvisoGuardado>();
        Conteos = Coleccion<Conteo>();
        Programaciones = Coleccion<ProgramacionDeConteo>();
        Notificaciones = Coleccion<Notificaciones.DispositivoDeNotificacion>();
        Operaciones = Coleccion<OperacionRecibida>();
    }

    private ColeccionEnMemoria<T> Coleccion<T>() where T : class, IDocumento => new(() => Interlocked.Increment(ref _marca));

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

    public INegocios Negocios => this;
    public IUsuarios Usuarios => this;
    public ISesiones Sesiones => this;

    Task INegocios.Crear(Negocio negocio)
    {
        _negocios[negocio.Id] = negocio;
        return Task.CompletedTask;
    }

    Task<Negocio?> INegocios.Obtener(Guid id) => Task.FromResult(_negocios.GetValueOrDefault(id));

    Task<IReadOnlyList<Negocio>> INegocios.Todos() => Task.FromResult<IReadOnlyList<Negocio>>(_negocios.Values.OrderBy(n => n.Nombre).ToList());

    Task INegocios.Actualizar(Negocio negocio)
    {
        _negocios[negocio.Id] = negocio;
        return Task.CompletedTask;
    }

    Task IUsuarios.Crear(Usuario usuario)
    {
        _usuarios[usuario.Id] = usuario;
        return Task.CompletedTask;
    }

    Task<Usuario?> IUsuarios.BuscarPorCorreo(string correo) =>
        Task.FromResult(_usuarios.Values.FirstOrDefault(u => string.Equals(u.Correo, correo, StringComparison.OrdinalIgnoreCase)));

    Task<Usuario?> IUsuarios.Obtener(Guid id) => Task.FromResult(_usuarios.GetValueOrDefault(id));

    Task<IReadOnlyList<Usuario>> IUsuarios.Todos(Guid negocioId) =>
        Task.FromResult<IReadOnlyList<Usuario>>(_usuarios.Values.Where(u => u.NegocioId == negocioId).OrderBy(u => u.Nombre).ToList());

    Task IUsuarios.Actualizar(Usuario usuario)
    {
        _usuarios[usuario.Id] = usuario;
        return Task.CompletedTask;
    }

    Task ISesiones.Crear(Sesion sesion)
    {
        _sesiones[sesion.Token] = sesion;
        return Task.CompletedTask;
    }

    Task<Sesion?> ISesiones.Obtener(string token) => Task.FromResult(_sesiones.GetValueOrDefault(token));
}
