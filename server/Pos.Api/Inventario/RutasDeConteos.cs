using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Inventario;

public sealed record PedidoConteo(List<Guid>? ProductoIds, Guid? CategoriaId, bool ExistenciasBajas = false, bool Todos = false);

public sealed record PedidoContado(decimal? Contado);

public sealed record PedidoProductosDeConteo(List<Guid>? ProductoIds);

/// <summary>Cómo ve una línea quien cuenta: el Cajero cuenta a ciegas, sin Existencias.</summary>
public sealed record LineaDeConteoVista(
    Guid ProductoId, string Nombre, string Unidad, decimal? Existencias, decimal? Contado, decimal? Diferencia, bool EnRevision, bool Aplicada);

public sealed record ConteoVista(Guid Id, string Estado, DateTimeOffset CreadoEn, Guid? ProgramacionId, List<LineaDeConteoVista> Lineas);

/// <summary>Conteos de inventario. Piden conexión. Los cuentan el Dueño o el Cajero; solo el Dueño aplica.</summary>
public static class RutasDeConteos
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var conteos = rutas.GrupoDelNegocio().MapGroup("/conteos");

        conteos.MapPost("", async (Guid negocioId, PedidoConteo pedido, HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            var conteo = await Crear(repos, negocioId, pedido, http.SesionActual().UsuarioId, reloj.GetUtcNow());
            if (conteo is null) return Errores.FaltanCampos(["productoIds", "categoriaId", "existenciasBajas", "todos"]);
            if (conteo.Lineas.Count == 0) return Errores.Invalido("sin_productos", "Ninguno de esos Productos lleva Existencias.");
            return Results.Ok(await Vista(repos, negocioId, http, conteo));
        });

        conteos.MapGet("", async (Guid negocioId, HttpContext http, IRepositorios repos) =>
        {
            var abiertos = (await repos.Conteos.Todos(negocioId)).Where(c => c.Estado == "abierto").Reverse().ToList();
            var vistas = new List<ConteoVista>();
            foreach (var c in abiertos) vistas.Add(await Vista(repos, negocioId, http, c));
            return Results.Ok(vistas);
        });

        conteos.MapGet("/{conteoId:guid}", async (Guid negocioId, Guid conteoId, HttpContext http, IRepositorios repos) =>
            await repos.Conteos.Obtener(negocioId, conteoId) is { } conteo
                ? Results.Ok(await Vista(repos, negocioId, http, conteo))
                : Errores.NoEncontrado("el Conteo"));

        // Cada Producto contado se guarda al momento: el avance sigue después o desde otra Caja.
        conteos.MapPut("/{conteoId:guid}/lineas/{productoId:guid}", async (Guid negocioId, Guid conteoId, Guid productoId, PedidoContado pedido,
            HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Contado is not { } contado || contado < 0) return Errores.FaltanCampos(["contado"]);
            if (await repos.Conteos.Obtener(negocioId, conteoId) is not { Estado: "abierto" } conteo) return Errores.NoEncontrado("el Conteo");
            var indice = conteo.Lineas.FindIndex(l => l.ProductoId == productoId);
            if (indice < 0) return Errores.NoEncontrado("el Producto en el Conteo");
            if (conteo.Lineas[indice].Aplicada) return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_aplicada", "Ese Producto ya se aplicó.");
            var producto = await repos.Productos.Obtener(negocioId, productoId);
            var lineas = conteo.Lineas.ToList();
            lineas[indice] = lineas[indice] with
            {
                Contado = contado, ExistenciasAlContar = producto?.Existencias ?? 0,
                ContadoPor = http.SesionActual().UsuarioId, ContadoEn = reloj.GetUtcNow(),
            };
            await repos.Conteos.Guardar(negocioId, conteo with { Lineas = lineas });
            return Results.NoContent();
        });

        // El Cajero manda a revisar por partes.
        conteos.MapPost("/{conteoId:guid}/revisar", async (Guid negocioId, Guid conteoId, PedidoProductosDeConteo pedido, IRepositorios repos) =>
        {
            if (await repos.Conteos.Obtener(negocioId, conteoId) is not { Estado: "abierto" } conteo) return Errores.NoEncontrado("el Conteo");
            var cuales = pedido.ProductoIds?.ToHashSet();
            var lineas = conteo.Lineas
                .Select(l => l.Contado is not null && (cuales is null || cuales.Contains(l.ProductoId)) ? l with { EnRevision = true } : l)
                .ToList();
            await repos.Conteos.Guardar(negocioId, conteo with { Lineas = lineas });
            return Results.NoContent();
        });

        // El Dueño aplica todo o por Producto: un Ajuste "Conteo físico" por cada diferencia.
        conteos.MapPost("/{conteoId:guid}/aplicar", async (Guid negocioId, Guid conteoId, PedidoProductosDeConteo pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Conteos.Obtener(negocioId, conteoId) is not { Estado: "abierto" } conteo) return Errores.NoEncontrado("el Conteo");
            var cuales = pedido.ProductoIds?.ToHashSet();
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var ahora = reloj.GetUtcNow();
            var lineas = conteo.Lineas.ToList();
            for (var i = 0; i < lineas.Count; i++)
            {
                var linea = lineas[i];
                if (linea.Aplicada || linea.Contado is not { } contado || (cuales is not null && !cuales.Contains(linea.ProductoId))) continue;
                var diferencia = contado - (linea.ExistenciasAlContar ?? 0);
                if (diferencia != 0 && await repos.Productos.Obtener(negocioId, linea.ProductoId) is { } producto)
                {
                    producto = producto with { Existencias = producto.Existencias + diferencia, TieneMovimientos = true };
                    await repos.Productos.Guardar(negocioId, producto);
                    await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
                    {
                        Id = Guid.NewGuid(), ProductoId = producto.Id, Tipo = "ajuste", Motivo = "conteo", ReferenciaId = conteo.Id,
                        Cantidad = diferencia, ExistenciasDespues = producto.Existencias, Costo = producto.Costo,
                        UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "", FechaHora = ahora,
                    });
                }
                lineas[i] = linea with { Aplicada = true, EnRevision = false };
            }
            conteo = conteo with { Lineas = lineas, Estado = lineas.All(l => l.Aplicada) ? "aplicado" : "abierto" };
            await repos.Conteos.Guardar(negocioId, conteo);
            return Results.Ok(await Vista(repos, negocioId, http, conteo));
        }).SoloDueno();
    }

    /// <summary>Arma un Conteo con los Productos elegidos que llevan Existencias. null si no se eligió nada.</summary>
    public static async Task<Conteo?> Crear(IRepositorios repos, Guid negocioId, PedidoConteo pedido, Guid quien, DateTimeOffset ahora, Guid? programacionId = null)
    {
        var productos = (await repos.Productos.Todos(negocioId)).Where(p => p.LlevaExistencias);
        if (pedido.ProductoIds is { Count: > 0 } ids) productos = productos.Where(p => ids.Contains(p.Id));
        else if (pedido.CategoriaId is { } categoria) productos = productos.Where(p => p.CategoriaId == categoria);
        else if (pedido.ExistenciasBajas) productos = productos.Where(p => p.Existencias < 0 || (p.Minimo is { } m && p.Existencias <= m));
        else if (!pedido.Todos) return null;
        var conteo = new Conteo
        {
            Id = Guid.NewGuid(), CreadoPor = quien, CreadoEn = ahora, ProgramacionId = programacionId,
            Lineas = productos.OrderBy(p => p.Nombre)
                .Select(p => new LineaDeConteo { ProductoId = p.Id, Nombre = p.Nombre, Unidad = p.UnidadBase.Codigo })
                .ToList(),
        };
        if (conteo.Lineas.Count > 0) await repos.Conteos.Guardar(negocioId, conteo);
        return conteo;
    }

    public static Task<ConteoVista> VistaDe(IRepositorios repos, Guid negocioId, HttpContext http, Conteo conteo) =>
        Vista(repos, negocioId, http, conteo);

    private static async Task<ConteoVista> Vista(IRepositorios repos, Guid negocioId, HttpContext http, Conteo conteo)
    {
        var esDueno = http.SesionActual().Rol == Rol.Dueno;
        var lineas = new List<LineaDeConteoVista>();
        foreach (var l in conteo.Lineas)
        {
            decimal? existencias = null;
            if (esDueno) existencias = (await repos.Productos.Obtener(negocioId, l.ProductoId))?.Existencias;
            lineas.Add(new LineaDeConteoVista(l.ProductoId, l.Nombre, l.Unidad, existencias, l.Contado,
                esDueno && l.Contado is { } c ? c - (l.ExistenciasAlContar ?? 0) : null, l.EnRevision, l.Aplicada));
        }
        return new ConteoVista(conteo.Id, conteo.Estado, conteo.CreadoEn, conteo.ProgramacionId, lineas);
    }
}
