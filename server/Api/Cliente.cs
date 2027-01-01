namespace Pos;

/// <summary>Persona que le compra al Negocio. El ticket de Clientes del MVP le agrega NIT o CUI y nota.</summary>
public record Cliente(Guid NegocioId, Guid Id, string Nombre, string Telefono)
{
    /// <summary>Lo decide el Dueño.</summary>
    public bool PuedeFiar { get; init; }
    /// <summary>El de Fiado. Nulo: sin Límite.</summary>
    public decimal? Limite { get; init; }
    /// <summary>Lo que debe por Fiados. Negativo: Saldo a favor.</summary>
    public decimal Saldo { get; init; }

    /// <summary>Lo que puede usar en otro Encargo, aunque no tenga "Puede fiar".</summary>
    public decimal AFavor => Math.Max(0, -Saldo);

    /// <summary>Si fiarle <paramref name="monto"/> lo deja debiendo más de su Límite.</summary>
    public bool PasaDelLimite(decimal monto) => Saldo + monto > Limite;

    /// <summary>Para saber si un teléfono se repite: solo los dígitos, sin el 502 de Guatemala.</summary>
    public string TelefonoClave
    {
        get
        {
            var digitos = string.Concat(Telefono.Where(char.IsAsciiDigit));
            return digitos.Length == 11 && digitos.StartsWith("502") ? digitos[3..] : digitos;
        }
    }
}
