using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

public sealed record PasoDeGuia(string Paso, bool Hecho);

public sealed record EstadoDeGuia(List<string> Pendientes, List<PasoDeGuia> PrimerosPasos, bool PrimerosPasosOcultos);

public sealed record PedidoNegocioDeGuia(string? Nombre, string? Regimen);

public sealed record PedidoPrimerosPasos(bool Ocultos);

/// <summary>
/// Ticket 38: la Guía de inicio del Dueño (pasos obligatorios, en orden) y Primeros pasos (lo que pudo saltar).
/// Una guía interrumpida retoma sola: cada paso se deduce de lo que ya está guardado.
/// </summary>
public static class RutasDeGuia
{
    public static readonly string[] Obligatorios = ["negocio", "avisoFel", "pin", "dispositivo", "primerTurno"];
    private static readonly string[] Marcables = ["impresora"];

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var guia = rutas.GrupoDelNegocio().MapGroup("/guia").SoloDueno();

        guia.MapGet("", async (Guid negocioId, HttpContext http, IRepositorios repos) =>
            Results.Ok(await Estado(repos, negocioId, http.SesionActual().UsuarioId)));

        guia.MapPut("/negocio", async (Guid negocioId, PedidoNegocioDeGuia pedido, IRepositorios repos) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre) || string.IsNullOrWhiteSpace(pedido.Regimen))
                return Errores.FaltanCampos(["nombre", "regimen"]);
            if (!Enum.TryParse<Regimen>(pedido.Regimen, out var regimen) || !Enum.IsDefined(regimen))
                return Errores.Invalido("regimen_invalido", "El Régimen debe ser General o Pequeño Contribuyente.");
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(ConGuia(negocio, g => g with { NegocioConfirmado = true }) with
            {
                Nombre = pedido.Nombre.Trim(), Regimen = regimen,
            });
            return Results.NoContent();
        });

        guia.MapPost("/aviso-fel", async (Guid negocioId, HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(ConGuia(negocio, g => g.AvisoFelConfirmadoEn is not null ? g : g with
            {
                AvisoFelConfirmadoEn = reloj.GetUtcNow(), AvisoFelConfirmadoPor = http.SesionActual().UsuarioId,
            }));
            return Results.NoContent();
        });

        guia.MapPost("/pasos/{paso}", async (Guid negocioId, string paso, IRepositorios repos) =>
        {
            if (!Marcables.Contains(paso)) return Errores.Invalido("paso_invalido", "Ese paso se marca solo al completarse.");
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(ConGuia(negocio, g => g.PasosHechos.Contains(paso) ? g : g with { PasosHechos = [.. g.PasosHechos, paso] }));
            return Results.NoContent();
        });

        guia.MapPut("/primeros-pasos", async (Guid negocioId, PedidoPrimerosPasos pedido, IRepositorios repos) =>
        {
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            await repos.Negocios.Actualizar(ConGuia(negocio, g => g with { PrimerosPasosOcultos = pedido.Ocultos }));
            return Results.NoContent();
        });
    }

    private static Negocio ConGuia(Negocio negocio, Func<GuiaDeInicio, GuiaDeInicio> cambio) =>
        negocio with { Configuracion = negocio.Configuracion with { Guia = cambio(negocio.Configuracion.Guia ?? new GuiaDeInicio { Terminada = true }) } };

    public static async Task<EstadoDeGuia> Estado(IRepositorios repos, Guid negocioId, Guid usuarioId)
    {
        var negocio = (await repos.Negocios.Obtener(negocioId))!;
        var guia = negocio.Configuracion.Guia;
        var dispositivos = await repos.Dispositivos.Todos(negocioId);
        var pendientes = new List<string>();
        if (guia is { Terminada: false })
        {
            var usuario = await repos.Usuarios.Obtener(usuarioId);
            if (!guia.NegocioConfirmado) pendientes.Add("negocio");
            if (guia.AvisoFelConfirmadoEn is null) pendientes.Add("avisoFel");
            if (usuario?.HashPin is null) pendientes.Add("pin");
            if (dispositivos.Count == 0) pendientes.Add("dispositivo");
            if (dispositivos.Count == 0 || (dispositivos.Any(d => d.Tipo == TipoDispositivo.Caja) && (await repos.Turnos.Todos(negocioId)).Count == 0))
                pendientes.Add("primerTurno");
            if (pendientes.Count == 0)
                await repos.Negocios.Actualizar(negocio with { Configuracion = negocio.Configuracion with { Guia = guia with { Terminada = true } } });
        }

        var pasos = new List<PasoDeGuia>();
        if (!dispositivos.Any(d => d.Tipo == TipoDispositivo.Caja)) pasos.Add(new("registrarCaja", false));
        var usuarios = await repos.Usuarios.Todos(negocioId);
        pasos.Add(new("productos", (await repos.Productos.Todos(negocioId)).Count > 0));
        pasos.Add(new("nit", !string.IsNullOrWhiteSpace(negocio.DatosFiscales?.Nit)));
        pasos.Add(new("logo", !string.IsNullOrWhiteSpace(negocio.DatosFiscales?.Logo)));
        pasos.Add(new("impresora", guia?.PasosHechos.Contains("impresora") == true));
        pasos.Add(new("cajeros", usuarios.Any(u => u.Rol == Rol.Cajero && u.Activo)));
        // Los Negocios de antes de la guía no ven Primeros pasos.
        return new EstadoDeGuia(pendientes, pasos, guia?.PrimerosPasosOcultos ?? true);
    }

    /// <summary>
    /// Para la Caja: no se vende en ningún dispositivo mientras falte un paso obligatorio. Abrir el primer Turno es el último paso,
    /// así que la Caja solo espera los anteriores.
    /// </summary>
    public static async Task<bool> PendienteParaVender(IRepositorios repos, Negocio negocio)
    {
        var guia = negocio.Configuracion.Guia;
        if (guia is null or { Terminada: true }) return false;
        if (!guia.NegocioConfirmado || guia.AvisoFelConfirmadoEn is null) return true;
        var duenos = (await repos.Usuarios.Todos(negocio.Id)).Where(u => u.Rol == Rol.Dueno && u.Activo);
        return !duenos.Any(u => u.HashPin is not null);
    }
}
