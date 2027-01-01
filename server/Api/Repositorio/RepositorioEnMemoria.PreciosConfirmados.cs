namespace Pos.Repositorio;

public partial class RepositorioEnMemoria
{
    private readonly List<(Guid NegocioId, PrecioConfirmado Confirmado)> _confirmados = [];

    public Task<bool> ConfirmarPrecio(Guid negocioId, PrecioConfirmado confirmado)
    {
        lock (_candado)
        {
            var existe = confirmado.Cosa.ProductoId is { } producto
                ? _productos.ContainsKey((negocioId, producto))
                : LineaDe(negocioId, confirmado.Cosa) is { ProductoId: null };
            if (existe) _confirmados.Add((negocioId, confirmado));
            return Task.FromResult(existe);
        }
    }

    public Task<IReadOnlyList<PrecioConfirmado>> PreciosConfirmados(Guid negocioId)
    {
        lock (_candado) return Task.FromResult(LeerConfirmados(negocioId));
    }

    private IReadOnlyList<PrecioConfirmado> LeerConfirmados(Guid negocioId)
    {
        var pagado = _viajesCerrados.Where(v => v.NegocioId == negocioId).SelectMany(v => v.Lineas.Values)
            .Select(l => l.Linea).Where(l => l is { Comprada: true, Marca.Precio: not null })
            .Select(l => (Cosa: DondeSeConfirma(negocioId, l.Cosa), l.Marca!.ProveedorId, En: l.CompradoEn)).ToList();
        return
        [
            .. from c in _confirmados
               where c.NegocioId == negocioId
               let confirmado = c.Confirmado
               select confirmado with
               {
                   Hasta = pagado
                       .Where(p => p.Cosa == confirmado.Cosa && p.ProveedorId == confirmado.ProveedorId && p.En >= confirmado.En)
                       .Select(p => p.En).Append(confirmado.Hasta).Min(),
               },
        ];
    }

    /// <summary>La línea de un Encargo que es un Producto usa lo confirmado del Producto.</summary>
    private Cosa DondeSeConfirma(Guid negocioId, Cosa cosa) =>
        LineaDe(negocioId, cosa)?.ProductoId is { } producto ? Cosa.DeLaTienda(producto) : cosa;

    /// <summary>La Entrada registró lo pagado: lo confirmado antes deja de usarse.</summary>
    private void DejarDeUsar(Entrada entrada)
    {
        var (ahora, antesDe) = (DateTime.UtcNow, PrecioConfirmado.FinDe(entrada.Fecha));
        for (var i = 0; i < _confirmados.Count; i++)
        {
            var (negocioId, c) = _confirmados[i];
            if (negocioId == entrada.NegocioId && c.Hasta is null && c.En < antesDe && entrada.Lineas.Any(l =>
                    l.Costo is not null && l.ProductoId == c.Cosa.ProductoId && l.ProveedorId == c.ProveedorId))
                _confirmados[i] = (negocioId, c with { Hasta = ahora });
        }
    }
}
