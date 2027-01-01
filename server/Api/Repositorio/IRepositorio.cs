namespace Pos.Repositorio;

/// <summary>
/// Todo lo que el servidor lee o guarda (ADR 0002). Cada área agrega su parte en archivos propios
/// (IRepositorio.Encargos.cs, RepositorioEnMemoria.Encargos.cs, RepositorioPostgres.Encargos.cs).
/// Cada método pide el Negocio y es una sola transacción: lo que debe guardarse junto va en un método.
/// </summary>
public partial interface IRepositorio
{
    /// <summary>Si el Negocio ya existe, no cambia nada.</summary>
    Task CrearNegocio(Negocio negocio, IReadOnlyList<Usuario> usuarios);
    Task<Negocio?> Negocio(Guid negocioId);
    Task<Usuario?> Usuario(Guid negocioId, Guid usuarioId);
    /// <summary>Los de todos los Negocios, por nombre: solo para elegir con cuál entrar en desarrollo.</summary>
    Task<IReadOnlyList<Usuario>> Usuarios();

    /// <summary>Las que el Dueño dejó encendidas, en orden.</summary>
    Task<IReadOnlyList<Funcion>> Funciones(Guid negocioId);
    /// <summary>
    /// Falso: no se apagó porque todavía hay algo abierto que la usa. Se revisa junto con guardar, para que nadie lo abra en medio.
    /// </summary>
    Task<bool> GuardarFuncion(Guid negocioId, Funcion funcion, bool encendida);
}
