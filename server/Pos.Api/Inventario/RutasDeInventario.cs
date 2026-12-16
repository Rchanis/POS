using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Inventario;

public sealed record PedidoLineaEntrada(Guid? ProductoId, string? Unidad, decimal? Equivalencia, decimal? Cantidad, decimal? Costo);

public sealed record PedidoEntrada(string? DeQuien, string? Nota, List<PedidoLineaEntrada>? Lineas);

/// <summary>Entradas de mercadería e historial por Producto. Pide conexión: es solo del servidor.</summary>
public static class RutasDeInventario
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var negocio = rutas.GrupoDelNegocio();

        negocio.MapPost("/entradas", async (Guid negocioId, PedidoEntrada pedido, HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Lineas is not { Count: > 0 }) return Errores.FaltanCampos(["lineas"]);
            var sesion = http.SesionActual();
            // El Cajero registra solo Cantidades: el Costo es información del Dueño.
            var conCosto = sesion.Rol == Rol.Dueno;
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var entrada = new Entrada
            {
                Id = Guid.NewGuid(),
                DeQuien = string.IsNullOrWhiteSpace(pedido.DeQuien) ? null : pedido.DeQuien.Trim(),
                Nota = string.IsNullOrWhiteSpace(pedido.Nota) ? null : pedido.Nota.Trim(),
                UsuarioId = sesion.UsuarioId,
                UsuarioNombre = usuario?.Nombre ?? "",
                FechaHora = reloj.GetUtcNow(),
            };

            var productos = new Dictionary<Guid, Producto>();
            foreach (var linea in pedido.Lineas)
            {
                if (linea.ProductoId is not { } productoId || string.IsNullOrWhiteSpace(linea.Unidad) || linea.Cantidad is not { } cantidad)
                    return Errores.FaltanCampos(["productoId", "unidad", "cantidad"]);
                if (cantidad <= 0) return Errores.Invalido("cantidad_invalida", "La Cantidad debe ser mayor que cero.");
                if (!productos.TryGetValue(productoId, out var producto))
                {
                    producto = await repos.Productos.Obtener(negocioId, productoId);
                    if (producto is null) return Errores.NoEncontrado("el Producto");
                }
                if (!producto.LlevaExistencias)
                    return Errores.Invalido("sin_existencias", $"{producto.Nombre} no lleva Existencias.");
                var equivalencia = linea.Equivalencia is > 0 ? linea.Equivalencia.Value : Existencias.Equivalencia(producto, linea.Unidad);
                if (equivalencia is null)
                    return Errores.Invalido("unidad_no_convertible", $"{producto.Nombre} no se lleva en {linea.Unidad}.");

                var costo = conCosto ? linea.Costo : null;
                var cantidadBase = cantidad * equivalencia.Value;
                var costoBase = costo / equivalencia.Value;
                producto = producto with
                {
                    Existencias = producto.Existencias + cantidadBase,
                    Costo = costoBase is { } c ? Existencias.CostoPromedio(producto.Existencias, producto.Costo, cantidadBase, c) : producto.Costo,
                    UltimoCosto = costoBase ?? producto.UltimoCosto,
                    TieneMovimientos = true,
                };
                productos[productoId] = producto;
                entrada.Lineas.Add(new LineaEntrada(productoId, linea.Unidad, equivalencia.Value, cantidad, costo, cantidadBase, costoBase));
            }

            // Se valida todo antes de guardar: una Entrada con una línea mala no aplica nada.
            await repos.Entradas.Guardar(negocioId, entrada);
            var despues = new Dictionary<Guid, decimal>();
            foreach (var linea in entrada.Lineas)
            {
                var antes = despues.TryGetValue(linea.ProductoId, out var e) ? e : (await repos.Productos.Obtener(negocioId, linea.ProductoId))!.Existencias;
                despues[linea.ProductoId] = antes + linea.CantidadBase;
                await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
                {
                    Id = Guid.NewGuid(), ProductoId = linea.ProductoId, Tipo = "entrada", ReferenciaId = entrada.Id,
                    Cantidad = linea.CantidadBase, ExistenciasDespues = despues[linea.ProductoId], Costo = linea.CostoBase,
                    UsuarioId = entrada.UsuarioId, UsuarioNombre = entrada.UsuarioNombre, DeQuien = entrada.DeQuien, Nota = entrada.Nota,
                    FechaHora = entrada.FechaHora,
                });
            }
            foreach (var producto in productos.Values) await repos.Productos.Guardar(negocioId, producto);
            return Results.Ok(entrada);
        });

        negocio.MapGet("/productos/{productoId:guid}/historial", async (Guid negocioId, Guid productoId, HttpContext http, IRepositorios repos) =>
        {
            var esDueno = http.SesionActual().Rol == Rol.Dueno;
            // Los movimientos no se reescriben: su marca sigue el orden en que se registraron. El más nuevo primero.
            var movimientos = (await repos.Movimientos.Todos(negocioId))
                .Where(m => m.ProductoId == productoId)
                .Reverse()
                .Select(m => esDueno ? m : m with { Costo = null });
            return Results.Ok(movimientos);
        });
    }
}
