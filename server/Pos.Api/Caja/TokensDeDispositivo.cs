using System.Security.Cryptography;
using System.Text;
using Pos.Api.Negocios;

namespace Pos.Api.Caja;

/// <summary>
/// El token de un dispositivo es "negocio.dispositivo.secreto". El servidor guarda solo el hash del secreto.
/// </summary>
public static class TokensDeDispositivo
{
    public static (string Token, string Hash) Nuevo(Guid negocioId, Guid dispositivoId)
    {
        var secreto = Contrasenas.NuevoToken();
        return ($"{negocioId:N}.{dispositivoId:N}.{secreto}", Hash(secreto));
    }

    public static bool Leer(string token, out Guid negocioId, out Guid dispositivoId, out string secreto)
    {
        var partes = token.Split('.');
        secreto = partes.Length == 3 ? partes[2] : "";
        dispositivoId = Guid.Empty;
        negocioId = Guid.Empty;
        return partes.Length == 3 && Guid.TryParse(partes[0], out negocioId) && Guid.TryParse(partes[1], out dispositivoId);
    }

    public static bool Verificar(string secreto, string hash) =>
        CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(Hash(secreto)), Encoding.ASCII.GetBytes(hash));

    private static string Hash(string secreto) => Convert.ToBase64String(SHA256.HashData(Encoding.UTF8.GetBytes(secreto)));
}
