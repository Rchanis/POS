using Pos.Repositorio;

namespace Pos;

/// <summary>Lo que impide apagar una Función. La app lo traduce por su código.</summary>
public record Motivo(string Codigo, int Cantidad);

/// <summary>Una Función que no siempre se puede apagar registra uno de estos en el Add… de su archivo.</summary>
public interface IMotivoParaNoApagar
{
    Funcion Funcion { get; }
    Task<Motivo?> Buscar(Guid negocioId);
}

public record EstadoFuncion(Funcion Funcion, bool Encendida, Motivo? Motivo);

/// <summary>Reglas de las Funciones opcionales de un Negocio.</summary>
public class Funciones(IRepositorio repositorio, IEnumerable<IMotivoParaNoApagar> motivos)
{
    /// <summary>Códigos del proveedor no cuenta mientras Compras esté apagada, pero queda guardada.</summary>
    public async Task<IReadOnlyList<Funcion>> Encendidas(Guid negocioId)
    {
        var guardadas = await repositorio.Funciones(negocioId);
        return guardadas.Contains(Funcion.Compras)
            ? guardadas
            : [.. guardadas.Where(f => f != Funcion.CodigosDelProveedor)];
    }

    public async Task<IReadOnlyList<EstadoFuncion>> Estados(Guid negocioId)
    {
        var encendidas = await Encendidas(negocioId);
        var estados = new List<EstadoFuncion>();
        foreach (var funcion in Enum.GetValues<Funcion>())
        {
            var encendida = encendidas.Contains(funcion);
            estados.Add(new(funcion, encendida, encendida ? await MotivoDe(negocioId, funcion) : null));
        }
        return estados;
    }

    public async Task Cambiar(Guid negocioId, Funcion funcion, bool encendida)
    {
        var encendidas = await Encendidas(negocioId);
        if (funcion == Funcion.CodigosDelProveedor && !encendidas.Contains(Funcion.Compras))
            throw new Rechazo("necesita_compras");
        if (encendidas.Contains(funcion) == encendida) return;
        if (!encendida && await MotivoDe(negocioId, funcion) is not null) throw new Rechazo("no_se_puede_apagar");
        if (!await repositorio.GuardarFuncion(negocioId, funcion, encendida)) throw new Rechazo("no_se_puede_apagar");
    }

    private async Task<Motivo?> MotivoDe(Guid negocioId, Funcion funcion)
    {
        foreach (var motivo in motivos.Where(m => m.Funcion == funcion))
            if (await motivo.Buscar(negocioId) is { } encontrado) return encontrado;
        return null;
    }
}
