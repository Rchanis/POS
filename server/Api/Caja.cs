namespace Pos;

/// <summary>Un dispositivo donde se cobra. Su serie la pone el servidor y no la comparte con ningún otro.</summary>
public record Caja(Guid NegocioId, Guid Id, string Nombre, string Serie);

/// <summary>Lo que va de abrir una Caja con su Fondo inicial hasta su Corte.</summary>
public record Turno(Guid NegocioId, Guid Id, Guid CajaId, Guid AbiertoPor, DateTime AbiertoEn, decimal FondoInicial)
{
    /// <summary>La de su Caja. Solo viene al leerlo.</summary>
    public string Serie { get; init; } = "";
    /// <summary>Nulo: sigue abierto.</summary>
    public CorteDeCaja? Corte { get; init; }

    /// <summary>"C1-0042": la serie de la Caja de este Turno y un número desde 1, con al menos cuatro cifras.</summary>
    public bool EsSuNumero(string numero) =>
        numero.StartsWith($"{Serie}-", StringComparison.Ordinal)
        && int.TryParse(numero.AsSpan(Serie.Length + 1), System.Globalization.NumberStyles.None,
            System.Globalization.CultureInfo.InvariantCulture, out var n)
        && n > 0 && numero == $"{Serie}-{n:D4}";
}

/// <summary>
/// El esperado es el que calculó la Caja al contar, con lo que recibió en ese Turno. No se edita.
/// </summary>
public record CorteDeCaja(Guid CortadoPor, DateTime CortadoEn, decimal Esperado, decimal Contado);

/// <summary>SaldoAFavor no trae ni saca dinero: lo pasa entre un Encargo y el Saldo del Cliente, y no cuenta en ningún Corte.</summary>
public enum MetodoDePago { Efectivo, Tarjeta, Transferencia, SaldoAFavor }

/// <summary>
/// Dinero que un Cliente deja por un Encargo entero, no por una línea. No es Venta: cuenta en el Turno en que se recibió.
/// Total y Dejado son lo que decía su documento: lo que valía lo pendiente y lo dejado hasta ese momento, con este.
/// </summary>
public record Anticipo(
    Guid NegocioId, Guid Id, Guid EncargoId, Guid TurnoId, string Numero, decimal Monto, MetodoDePago Metodo,
    string? Referencia, Guid? FotoId, Guid RecibidoPor, DateTime RecibidoEn, decimal Total, decimal Dejado)
{
    /// <summary>El nombre de quien lo recibió. Solo viene al leerlo.</summary>
    public string Usuario { get; init; } = "";
}
