using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Catalogo;

public sealed record PedidoRenombrarCategoria(string? Nombre);

public sealed record PedidoUnidad(string? Codigo, string? Nombre, string? Plural, int? Decimales);

/// <summary>Catálogo: Productos y Unidades de medida propias. Solo el Dueño y con conexión.</summary>
public static class RutasDeProductos
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var productos = rutas.GrupoDelNegocio().MapGroup("/productos");

        // El Cajero ve el catálogo y las Existencias, nunca el Costo.
        productos.MapGet("", async (Guid negocioId, HttpContext http, IRepositorios repos) =>
        {
            var todos = await repos.Productos.Todos(negocioId);
            return Results.Ok(http.SesionActual().Rol == Rol.Dueno ? todos : todos.Select(p => p with { Costo = null, UltimoCosto = null }));
        });

        // Lo que falta terminar: Altas rápidas y Productos sin Costo o sin Existencias registradas.
        productos.MapGet("/por-completar", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Productos.Todos(negocioId))
                .Where(p => p.AltaRapida || (p.LlevaExistencias && (p.Costo is null || p.Existencias == 0)))
                .OrderBy(p => p.Nombre))).SoloDueno();

        productos.MapPost("", async (Guid negocioId, PedidoProducto pedido, Catalogo catalogo, IRepositorios repos) =>
        {
            var (producto, error) = await catalogo.Armar(negocioId, null, pedido);
            if (error is not null) return error;
            await repos.Productos.Guardar(negocioId, producto!);
            return Results.Created($"/negocios/{negocioId}/productos/{producto!.Id}", producto);
        }).SoloDueno();

        productos.MapPut("/{productoId:guid}", async (Guid negocioId, Guid productoId, PedidoProducto pedido, Catalogo catalogo, IRepositorios repos) =>
        {
            var actual = await repos.Productos.Obtener(negocioId, productoId);
            if (actual is null) return Errores.NoEncontrado("el Producto");
            var (producto, error) = await catalogo.Armar(negocioId, actual, pedido);
            if (error is not null) return error;
            await repos.Productos.Guardar(negocioId, producto!);
            return Results.Ok(producto);
        }).SoloDueno();

        var categorias = rutas.GrupoDelNegocio().MapGroup("/categorias");

        categorias.MapGet("", async (Guid negocioId, IRepositorios repos) => Results.Ok(await repos.Categorias.Todos(negocioId)));

        categorias.MapPost("", async (Guid negocioId, PedidoRenombrarCategoria pedido, IRepositorios repos) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Nombre)) return Errores.FaltanCampos(["nombre"]);
            var categoria = new Categoria { Id = Guid.NewGuid(), Nombre = pedido.Nombre.Trim() };
            await repos.Categorias.Guardar(negocioId, categoria);
            return Results.Created($"/negocios/{negocioId}/categorias/{categoria.Id}", categoria);
        }).SoloDueno();

        var unidades = rutas.GrupoDelNegocio().MapGroup("/unidades");

        unidades.MapGet("", async (Guid negocioId, IRepositorios repos) => Results.Ok(await repos.Unidades.Todos(negocioId)));

        unidades.MapPost("", async (Guid negocioId, PedidoUnidad pedido, Catalogo catalogo, IRepositorios repos) =>
        {
            var faltan = new List<string>();
            if (string.IsNullOrWhiteSpace(pedido.Codigo)) faltan.Add("codigo");
            if (string.IsNullOrWhiteSpace(pedido.Nombre)) faltan.Add("nombre");
            if (pedido.Decimales is null) faltan.Add("decimales");
            if (faltan.Count > 0) return Errores.FaltanCampos(faltan);
            var codigo = pedido.Codigo!.Trim();
            if (codigo.Length > 3) return Errores.Invalido("codigo_largo", "La abreviatura es de hasta 3 letras (sale en el Ticket).");
            if (pedido.Decimales is < 0 or > 3) return Errores.Invalido("decimales_invalidos", "Una unidad acepta de 0 a 3 decimales.");
            if ((await catalogo.Unidades(negocioId)).ContainsKey(codigo))
                return Errores.Invalido("unidad_repetida", $"Ya existe una unidad \"{codigo}\".");
            var unidad = new UnidadPropia
            {
                Id = Guid.NewGuid(), Codigo = codigo, Nombre = pedido.Nombre!.Trim(),
                Plural = string.IsNullOrWhiteSpace(pedido.Plural) ? pedido.Nombre!.Trim() : pedido.Plural.Trim(),
                Decimales = pedido.Decimales!.Value,
            };
            await repos.Unidades.Guardar(negocioId, unidad);
            return Results.Created($"/negocios/{negocioId}/unidades/{unidad.Id}", unidad);
        }).SoloDueno();
    }
}
