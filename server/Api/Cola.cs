using System.Text.Json;

namespace Pos;

/// <summary>Algo hecho en una Caja, quizá sin conexión. El id nace en el dispositivo.</summary>
public record OperacionSubida(Guid Id, string Tipo, JsonElement Datos);

/// <summary>Un tipo de operación que sube por la cola; se registra en el Add… de su archivo.</summary>
public interface IOperacionDeCola
{
    string Tipo { get; }

    /// <summary>
    /// Puede llegar dos veces: lo que crea usa el id de la operación como llave, y repetirla no hace nada.
    /// No revisa si la Función está encendida: lo que ya pasó en la Caja se acepta aunque se haya apagado después.
    /// Los permisos del Usuario sí los revisa. Para decir que no, lanza Rechazo.
    /// </summary>
    Task Aplicar(Sesion sesion, Guid id, JsonElement datos);
}

public record RespuestaDeCola(Guid Id, string? Rechazo);

public class Cola(Sesion sesion, IEnumerable<IOperacionDeCola> tipos)
{
    /// <summary>En orden. Una rechazada no detiene a las que siguen.</summary>
    public async Task<IReadOnlyList<RespuestaDeCola>> Subir(IReadOnlyList<OperacionSubida> operaciones)
    {
        var respuestas = new List<RespuestaDeCola>();
        foreach (var operacion in operaciones) respuestas.Add(new(operacion.Id, await Aplicar(operacion)));
        return respuestas;
    }

    private async Task<string?> Aplicar(OperacionSubida operacion)
    {
        var tipo = tipos.FirstOrDefault(t => t.Tipo == operacion.Tipo);
        if (tipo is null) return "operacion_desconocida";
        try
        {
            await tipo.Aplicar(sesion, operacion.Id, operacion.Datos);
            return null;
        }
        catch (Rechazo rechazo)
        {
            return rechazo.Codigo;
        }
        catch (JsonException)
        {
            return "datos_invalidos";
        }
    }
}
