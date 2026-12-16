using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Caja;

public sealed record PedidoDispositivo(TipoDispositivo? Tipo);

public sealed record PedidoRenombrar(string? Nombre);

/// <summary>Lo que la API muestra de un dispositivo. El token solo viaja una vez, al registrarlo.</summary>
public sealed record DispositivoVista(
    Guid Id, TipoDispositivo Tipo, string Nombre, string? Serie, DisenoCaja? Diseno, string? Token = null,
    DateTimeOffset? UltimaSincronizacion = null, string? UltimoTicket = null, bool DadoDeBaja = false, int PendientesSinSubir = 0)
{
    public static DispositivoVista De(Dispositivo d, string? token = null) => new(d.Id, d.Tipo, d.Nombre, d.Serie, d.Diseno, token,
        d.UltimaSincronizacion, d.UltimoTicket, d.DadoDeBajaEn is not null, d.PendientesSinSubir);
}

public sealed record PedidoCorteForzado(decimal? Contado, decimal? SeQueda, string? Nota);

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

    /// <summary>Ticket 45: Dar de baja, Reemplazar Caja y Corte forzado.</summary>
    public static void MapearBajas(IEndpointRouteBuilder rutas)
    {
        var dispositivos = rutas.GrupoDelNegocio().MapGroup("/dispositivos");

        // Un dispositivo perdido: al reconectarse sube lo pendiente (marcado) y borra sus datos.
        dispositivos.MapPost("/{dispositivoId:guid}/baja", async (Guid negocioId, Guid dispositivoId, IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Dispositivos.Obtener(negocioId, dispositivoId) is not { } dispositivo) return Errores.NoEncontrado("el dispositivo");
            if (dispositivo.DadoDeBajaEn is null) await repos.Dispositivos.Guardar(negocioId, dispositivo with { DadoDeBajaEn = reloj.GetUtcNow() });
            return Results.NoContent();
        }).SoloDueno();

        // La Caja nueva hereda nombre y Diseño de caja, con una serie nueva para no chocar con Ventas viejas que suban tarde.
        dispositivos.MapPost("/{dispositivoId:guid}/reemplazar", async (Guid negocioId, Guid dispositivoId, IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Dispositivos.Obtener(negocioId, dispositivoId) is not { } vieja) return Errores.NoEncontrado("el dispositivo");
            if (vieja.Tipo != TipoDispositivo.Caja) return Errores.Invalido("no_es_caja", "Solo se reemplaza una Caja.");
            if (vieja.ReemplazadaPor is not null) return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_reemplazada", "Esa Caja ya se reemplazó.");
            var series = (await repos.Dispositivos.Todos(negocioId)).Select(d => d.Serie).OfType<string>().ToHashSet();
            var id = Guid.NewGuid();
            var (token, hash) = TokensDeDispositivo.Nuevo(negocioId, id);
            var nueva = new Dispositivo
            {
                Id = id, Tipo = TipoDispositivo.Caja, Nombre = vieja.Nombre, Serie = SerieDeReemplazo(vieja.Serie ?? "C", series),
                HashToken = hash, Diseno = vieja.Diseno,
            };
            await repos.Dispositivos.Guardar(negocioId, nueva);
            await repos.Dispositivos.Guardar(negocioId, vieja with { DadoDeBajaEn = vieja.DadoDeBajaEn ?? reloj.GetUtcNow(), ReemplazadaPor = id });
            return Results.Ok(DispositivoVista.De(nueva, token));
        }).SoloDueno();

        // El Turno que quedó abierto en una Caja perdida: el Dueño cuenta lo que quedó en la gaveta. El esperado sale de lo que subió.
        rutas.GrupoDelNegocio().MapPost("/turnos/{turnoId:guid}/corte-forzado", async (Guid negocioId, Guid turnoId, PedidoCorteForzado pedido,
            HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Contado is not { } contado) return Errores.FaltanCampos(["contado"]);
            if (await repos.Turnos.Obtener(negocioId, turnoId) is not { } turno) return Errores.NoEncontrado("el Turno");
            if (turno.Corte is not null) return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_cortado", "El Turno ya tiene su Corte de caja.");
            var ventas = (await repos.Ventas.Todos(negocioId)).Where(v => v.TurnoId == turnoId && v.Estado != "anulada").ToList();
            var efectivo = ventas.Sum(v => v.Pagos.Where(p => p.Metodo == Configuracion.Efectivo).Sum(p => p.Monto) - v.Vuelto);
            var esperado = turno.FondoInicial + efectivo
                + turno.Movimientos.Where(m => m.Tipo == "entrada").Sum(m => m.Monto) - turno.Movimientos.Where(m => m.Tipo == "salida").Sum(m => m.Monto)
                + turno.Abonos.Where(a => a.Metodo == Configuracion.Efectivo).Sum(a => a.Monto)
                - turno.Devoluciones.Where(d => d.Metodo == Configuracion.Efectivo).Sum(d => d.Dinero);
            var ahora = reloj.GetUtcNow();
            var usuario = http.SesionActual().UsuarioId;
            var corte = new CorteCaja
            {
                Id = Guid.NewGuid(), TurnoId = turnoId, FechaHora = ahora, UsuarioId = usuario, FondoInicial = turno.FondoInicial,
                Esperado = esperado, Contado = contado, Diferencia = contado - esperado, SeQueda = pedido.SeQueda ?? 0, Forzado = true,
                AbiertoEn = turno.AbiertoEn, PrimerTicket = ventas.MinBy(v => v.FechaHora)?.Numero, UltimoTicket = ventas.MaxBy(v => v.FechaHora)?.Numero,
            };
            var notas = string.IsNullOrWhiteSpace(pedido.Nota) ? turno.NotasDelCorte : [.. turno.NotasDelCorte, new NotaDelCorte(pedido.Nota.Trim(), usuario, ahora)];
            await repos.Turnos.Guardar(negocioId, turno with { Corte = corte, NotasDelCorte = notas });
            return Results.Ok(corte);
        }).SoloDueno();

        // Los Turnos abiertos, para elegir cuál cortar a la fuerza.
        rutas.GrupoDelNegocio().MapGet("/turnos/abiertos", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Turnos.Todos(negocioId)).Where(t => t.Corte is null).OrderBy(t => t.AbiertoEn))).SoloDueno();
    }

    /// <summary>"C2" → "C2B" → "C2C"…, saltando las que ya existan.</summary>
    public static string SerieDeReemplazo(string serie, IReadOnlySet<string> existentes)
    {
        var raiz = serie.TrimEnd('B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z');
        if (raiz.Length == 0 || !char.IsDigit(raiz[^1])) raiz = serie;
        for (var letra = 'B'; letra <= 'Z'; letra++)
            if (!existentes.Contains(raiz + letra)) return raiz + letra;
        return raiz + "-" + existentes.Count;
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
