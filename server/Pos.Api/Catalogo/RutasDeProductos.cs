using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Catalogo;

public sealed record PedidoProducto(string? Nombre, string? UnidadBase, decimal? Precio);

public sealed record PedidoEditarProducto(string? Nombre, decimal? Precio);

/// <summary>Catálogo: crear, editar y listar Productos. Solo el Dueño y con conexión.</summary>
public static class RutasDeProductos
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var productos = rutas.GrupoDelNegocio().MapGroup("/productos");

        productos.MapGet("", async (Guid negocioId, IRepositorios repos) => Results.Ok(await repos.Productos.Todos(negocioId)));

        productos.MapPost("", async (Guid negocioId, PedidoProducto pedido, IRepositorios repos) =>
        {
            var faltan = new List<string>();
            if (string.IsNullOrWhiteSpace(pedido.Nombre)) faltan.Add("nombre");
            if (string.IsNullOrWhiteSpace(pedido.UnidadBase)) faltan.Add("unidadBase");
            if (pedido.Precio is null) faltan.Add("precio");
            if (faltan.Count > 0) return Errores.FaltanCampos(faltan);
            var unidad = Medidas.Predefinida(pedido.UnidadBase);
            if (unidad is null) return Errores.Invalido("unidad_desconocida", $"No existe la unidad \"{pedido.UnidadBase}\".");
            if (pedido.Precio < 0) return Errores.Invalido("precio_invalido", "El precio no puede ser negativo.");

            var producto = new Producto
            {
                Id = Guid.NewGuid(),
                Nombre = pedido.Nombre!.Trim(),
                UnidadBase = unidad,
                Precio = pedido.Precio,
            };
            await repos.Productos.Guardar(negocioId, producto);
            return Results.Created($"/negocios/{negocioId}/productos/{producto.Id}", producto);
        }).SoloDueno();

        productos.MapPut("/{productoId:guid}", async (Guid negocioId, Guid productoId, PedidoEditarProducto pedido, IRepositorios repos) =>
        {
            var producto = await repos.Productos.Obtener(negocioId, productoId);
            if (producto is null) return Errores.NoEncontrado("el Producto");
            var faltan = new List<string>();
            if (string.IsNullOrWhiteSpace(pedido.Nombre)) faltan.Add("nombre");
            if (pedido.Precio is null) faltan.Add("precio");
            if (faltan.Count > 0) return Errores.FaltanCampos(faltan);
            if (pedido.Precio < 0) return Errores.Invalido("precio_invalido", "El precio no puede ser negativo.");

            producto = producto with { Nombre = pedido.Nombre!.Trim(), Precio = pedido.Precio };
            await repos.Productos.Guardar(negocioId, producto);
            return Results.Ok(producto);
        }).SoloDueno();
    }
}
