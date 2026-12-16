using System.Security.Cryptography;

namespace Pos.Api.Negocios;

/// <summary>Hash de contraseñas y PIN con PBKDF2 (incluido en .NET, sin librerías extra).</summary>
public static class Contrasenas
{
    private const int Iteraciones = 100_000;

    /// <summary>
    /// Menos iteraciones para el PIN: la Caja lo verifica sin conexión en celulares baratos. El PIN de 4 dígitos
    /// lo protege sobre todo el bloqueo tras 5 intentos; el hash evita que viaje o se guarde en claro.
    /// </summary>
    private const int IteracionesPin = 20_000;

    public static string Hash(string contrasena) => Hash(contrasena, Iteraciones);

    public static string HashPin(string pin) => Hash(pin, IteracionesPin);

    private static string Hash(string secreto, int iteraciones)
    {
        var sal = RandomNumberGenerator.GetBytes(16);
        var hash = Rfc2898DeriveBytes.Pbkdf2(secreto, sal, iteraciones, HashAlgorithmName.SHA256, 32);
        return $"{iteraciones}.{Convert.ToBase64String(sal)}.{Convert.ToBase64String(hash)}";
    }

    public static bool Verificar(string contrasena, string? guardado)
    {
        if (string.IsNullOrEmpty(guardado)) return false;
        var partes = guardado.Split('.');
        if (partes.Length != 3) return false;
        var sal = Convert.FromBase64String(partes[1]);
        var esperado = Convert.FromBase64String(partes[2]);
        var hash = Rfc2898DeriveBytes.Pbkdf2(contrasena, sal, int.Parse(partes[0]), HashAlgorithmName.SHA256, esperado.Length);
        return CryptographicOperations.FixedTimeEquals(hash, esperado);
    }

    public static string NuevoToken() => Convert.ToBase64String(RandomNumberGenerator.GetBytes(32))
        .Replace('+', '-').Replace('/', '_').TrimEnd('=');
}
