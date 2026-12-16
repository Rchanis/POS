using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Negocios;
using Pos.Api.Repositorios;

namespace Pos.Api.Caja;

/// <summary>
/// Lo que la Caja baja: los cambios del catálogo desde su marca, la configuración del Negocio y su propio dispositivo.
/// </summary>
public sealed record Bajada(
    long Marca, NegocioVista Negocio, DispositivoVista Dispositivo, IReadOnlyList<Producto> Productos,
    IReadOnlyList<UnidadMedida> Unidades, IReadOnlyList<Categoria> Categorias, IReadOnlyList<UsuarioDeCaja> Usuarios,
    IReadOnlyList<Cliente> Clientes);

/// <summary>La sincronización de la Caja: bajada (ticket 04) y subida de la cola (ticket 06).</summary>
public static class RutasDeSincronizacion
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var caja = rutas.GrupoDeLaCaja();

        caja.MapGet("/bajada", async (Guid negocioId, long? marca, int? pendientes, HttpContext http, IRepositorios repos, TimeProvider reloj,
            EstadosDePago estados) =>
        {
            var desde = marca ?? 0;
            // La cola ya subió (la Caja sube antes de bajar): un dispositivo dado de baja borra sus datos.
            if (http.DispositivoActual().DadoDeBajaEn is not null)
                return Errores.Respuesta(StatusCodes.Status410Gone, "dado_de_baja", "Este dispositivo fue dado de baja: se borran sus datos.");
            // Para avisar en Reportes qué Caja tiene Ventas o cortes sin subir.
            if (await repos.Dispositivos.Obtener(negocioId, http.DispositivoActual().Id) is { } guardado)
                await repos.Dispositivos.Guardar(negocioId, guardado with { UltimaSincronizacion = reloj.GetUtcNow(), PendientesSinSubir = pendientes ?? 0 });
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            var productos = await repos.Productos.CambiosDesde(negocioId, desde);
            var unidades = await repos.Unidades.CambiosDesde(negocioId, desde);
            var categorias = await repos.Categorias.CambiosDesde(negocioId, desde);
            var clientes = await repos.Clientes.CambiosDesde(negocioId, desde);
            return Results.Ok(new Bajada(
                new[] { desde, productos.Marca, unidades.Marca, categorias.Marca, clientes.Marca }.Max(),
                estados.Vista(negocio) with { GuiaPendiente = await RutasDeGuia.PendienteParaVender(repos, negocio) },
                DispositivoVista.De(http.DispositivoActual()),
                // El Costo es información del Dueño: no baja a la Caja.
                productos.Documentos.Select(p => p with { Costo = null, UltimoCosto = null }).ToList(),
                unidades.Documentos.Select(u => u.ComoUnidad()).ToList(),
                categorias.Documentos,
                // Los Usuarios bajan siempre completos: así la Caja se entera de PIN cambiados y Cajeros desactivados.
                await RutasDeUsuarios.ParaLaCaja(repos, negocioId),
                clientes.Documentos));
        });

        caja.MapPost("/subida", async (Guid negocioId, PedidoSubida pedido, HttpContext http, Subida subida) =>
            Results.Ok(await subida.Procesar(negocioId, http.DispositivoActual(), pedido.Operaciones ?? [])));
    }
}
