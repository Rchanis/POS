namespace Pos;

/// <summary>Persona que le compra al Negocio. El ticket de Clientes del MVP le agrega NIT o CUI, nota y Fiado.</summary>
public record Cliente(Guid NegocioId, Guid Id, string Nombre, string Telefono)
{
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
