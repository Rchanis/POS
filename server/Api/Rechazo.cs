namespace Pos;

/// <summary>
/// Una regla del negocio dice que no. La API responde { "codigo": "..." } y la app lo traduce;
/// en la cola, se rechaza solo esa operación.
/// </summary>
public class Rechazo(string codigo, int estado = StatusCodes.Status409Conflict) : Exception(codigo)
{
    public string Codigo { get; } = codigo;
    public int Estado { get; } = estado;
}
