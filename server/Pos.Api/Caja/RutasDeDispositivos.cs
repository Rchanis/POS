using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Caja;

public sealed record PedidoDispositivo(TipoDispositivo? Tipo);

public sealed record PedidoRenombrar(string? Nombre);

/// <summary>Lo que la API muestra de un dispositivo. El token solo viaja una vez, al registrarlo.</summary>
public sealed record DispositivoVista(Guid Id, TipoDispositivo Tipo, string Nombre, string? Serie, string? Token = null)
{
    public static DispositivoVista De(Dispositivo d, string? token = null) => new(d.Id, d.Tipo, d.Nombre, d.Serie, token);
}

/// <summary>Registrar y renombrar dispositivos (sesión de Dueño).</summary>
public static class RutasDeDispositivos
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var dispositivos = rutas.GrupoDelNegocio().MapGroup("/dispositivos");

        dispositivos.MapPost("", async (Guid negocioId, PedidoDispositivo pedido, IRepositorios repos) =>
        {
            if (pedido.Tipo is null) return Errores.FaltanCampos(["tipo"]);
            var id = Guid.NewGuid();
            var (token, hash) = TokensDeDispositivo.Nuevo(negocioId, id);
            var dispositivo = pedido.Tipo == TipoDispositivo.Caja
                ? await NuevaCaja(repos, negocioId, id, hash)
                : new Dispositivo { Id = id, Tipo = TipoDispositivo.SoloAdministrar, Nombre = "Solo administrar", HashToken = hash };
            await repos.Dispositivos.Guardar(negocioId, dispositivo);
            return Results.Ok(DispositivoVista.De(dispositivo, token));
        }).SoloDueno();

        dispositivos.MapPut("/{dispositivoId:guid}", async (Guid negocioId, Guid dispositivoId, PedidoRenombrar pedido, IRepositorios repos) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre)) return Errores.FaltanCampos(["nombre"]);
            var dispositivo = await repos.Dispositivos.Obtener(negocioId, dispositivoId);
            if (dispositivo is null) return Errores.NoEncontrado("el dispositivo");
            dispositivo = dispositivo with { Nombre = pedido.Nombre.Trim() };
            await repos.Dispositivos.Guardar(negocioId, dispositivo);
            return Results.Ok(DispositivoVista.De(dispositivo));
        }).SoloDueno();
    }

    /// <summary>La Caja N se llama "Caja N" y su serie es "CN".</summary>
    private static async Task<Dispositivo> NuevaCaja(IRepositorios repos, Guid negocioId, Guid id, string hash)
    {
        var numero = (await repos.Dispositivos.Todos(negocioId)).Count(d => d.Tipo == TipoDispositivo.Caja) + 1;
        return new Dispositivo { Id = id, Tipo = TipoDispositivo.Caja, Nombre = $"Caja {numero}", Serie = $"C{numero}", HashToken = hash };
    }
}
