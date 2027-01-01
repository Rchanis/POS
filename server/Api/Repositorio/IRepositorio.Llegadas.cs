namespace Pos.Repositorio;

public partial interface IRepositorio
{
    /// <summary>Nulo mientras nadie haya cambiado la lista. Después del primero siempre hay uno.</summary>
    Task<Guid?> ViajeAbierto(Guid negocioId);
    /// <summary>Lo comprado en el Viaje abierto.</summary>
    Task<PorLlegar> PorLlegar(Guid negocioId);

    /// <summary>
    /// Todo junto: lo de los Encargos abiertos pasa a Tienda con su Costo, lo demás entra en una Entrada con el id del
    /// Viaje, se actualizan los últimos precios, se cierra el Viaje y se abre el siguiente con lo que quedó pendiente.
    /// <paramref name="visto"/> es la Huella de lo que la persona confirmó; repetirlo con la misma no hace nada.
    /// Se bloquea en este orden: el Negocio, el Viaje y los Encargos.
    /// </summary>
    Task<ResultadoDeLlegada> CerrarViaje(Guid negocioId, Guid viajeId, string visto, DateOnly fecha, Guid usuarioId);

    /// <summary>Lo que llegó en un Viaje cerrado, para revisarlo después.</summary>
    Task<IReadOnlyList<CosaRecibida>> Recibido(Guid negocioId, Guid viajeId);

    /// <summary>De la llegada más vieja a la más nueva.</summary>
    Task<IReadOnlyList<SinCosto>> SinCosto(Guid negocioId);
    /// <summary>
    /// Promedia contra las Existencias y el Costo de ahora, y actualiza el último precio por la fecha de la Entrada.
    /// Repetirlo con el mismo Costo no hace nada.
    /// </summary>
    Task<ResultadoDeCosto> CompletarCostoDeEntrada(Guid negocioId, Guid entradaId, int numero, decimal costo);
    /// <summary>Igual, para algo apartado que vino en un Viaje: no toca Existencias.</summary>
    Task<ResultadoDeCosto> CompletarCostoDeEncargo(Guid negocioId, Guid encargoId, Guid lineaId, decimal costo);
}
