namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>
    /// Todo junto: la Entrada, las Existencias con su Costo promedio y, en las líneas con Proveedor, su último precio
    /// si la fecha no es más vieja que la del guardado. Si el id ya existe no cambia nada y devuelve falso.
    /// </summary>
    Task<bool> RegistrarEntrada(Entrada entrada);
    Task<Entrada?> Entrada(Guid negocioId, Guid entradaId);
    /// <summary>La fecha más nueva primero y, el mismo día, la última que se guardó.</summary>
    Task<IReadOnlyList<Entrada>> Entradas(Guid negocioId, int cuantas);

    /// <summary>De los Productos que ya tuvieron algún movimiento.</summary>
    Task<IReadOnlyList<Existencias>> Existencias(Guid negocioId);
}
