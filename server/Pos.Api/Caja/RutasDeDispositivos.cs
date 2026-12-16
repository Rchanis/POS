using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Caja;

public sealed record PedidoDispositivo(TipoDispositivo? Tipo);

public sealed record PedidoRenombrar(string? Nombre);

/// <summary>Lo que la API muestra de un dispositivo. El token solo viaja una vez, al registrarlo.</summary>
public sealed record DispositivoVista(Guid Id, TipoDispositivo Tipo, string Nombre, string? Serie, DisenoCaja? Diseno, string? Token = null)
{
    public static DispositivoVista De(Dispositivo d, string? token = null) => new(d.Id, d.Tipo, d.Nombre, d.Serie, d.Diseno, token);
}

/// <summary>Ver, registrar y renombrar dispositivos (sesión de Dueño).</summary>
public static class RutasDeDispositivos
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var dispositivos = rutas.GrupoDelNegocio().MapGroup("/dispositivos");

        dispositivos.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Dispositivos.Todos(negocioId)).Select(d => DispositivoVista.De(d)))).SoloDueno();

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

    /// <summary>El Dueño elige el Diseño de caja de cada Caja.</summary>
    public static void MapearDisenos(IEndpointRouteBuilder rutas) =>
        rutas.GrupoDelNegocio().MapPut("/dispositivos/{dispositivoId:guid}/diseno",
            async (Guid negocioId, Guid dispositivoId, DisenoCaja diseno, IRepositorios repos) =>
            {
                var dispositivo = await repos.Dispositivos.Obtener(negocioId, dispositivoId);
                if (dispositivo is null) return Errores.NoEncontrado("el dispositivo");
                if (dispositivo.Tipo != TipoDispositivo.Caja)
                    return Errores.Invalido("no_es_caja", "Solo una Caja tiene Diseño de caja.");
                dispositivo = dispositivo with { Diseno = diseno };
                await repos.Dispositivos.Guardar(negocioId, dispositivo);
                return Results.Ok(DispositivoVista.De(dispositivo));
            }).SoloDueno();

    /// <summary>La Caja N se llama "Caja N" y su serie es "CN".</summary>
    private static async Task<Dispositivo> NuevaCaja(IRepositorios repos, Guid negocioId, Guid id, string hash)
    {
        var numero = (await repos.Dispositivos.Todos(negocioId)).Count(d => d.Tipo == TipoDispositivo.Caja) + 1;
        return new Dispositivo
        {
            Id = id, Tipo = TipoDispositivo.Caja, Nombre = $"Caja {numero}", Serie = $"C{numero}", HashToken = hash, Diseno = new DisenoCaja(),
        };
    }
}
