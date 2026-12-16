using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Inventario;

public sealed record PedidoLineaEntrada(Guid? ProductoId, string? Unidad, decimal? Equivalencia, decimal? Cantidad, decimal? Costo);

public sealed record PedidoAjuste(string? Motivo, decimal? Cantidad, decimal? Contado, string? Nota);

public sealed record PedidoMinimo(decimal? Minimo);

public sealed record PedidoCostoDeLinea(int Indice, decimal? Costo);

public sealed record PedidoCostos(List<PedidoCostoDeLinea>? Lineas);

public sealed record PedidoCosto(decimal? Costo);

public sealed record PedidoPrecio(decimal? Precio);

/// <summary>Cómo queda el margen de un Producto al completar el Costo de una Entrada; con aviso si baja.</summary>
public sealed record MargenDeLinea(
    Guid ProductoId, string Nombre, decimal? CostoAnterior, decimal? CostoNuevo, decimal? Precio,
    decimal? MargenAnterior, decimal? MargenNuevo, bool MargenBaja);

public sealed record ProductoBajo(Guid Id, string Nombre, string Unidad, decimal Existencias, decimal? Minimo);

public sealed record PedidoEntrada(string? DeQuien, string? Nota, List<PedidoLineaEntrada>? Lineas);

/// <summary>Entradas de mercadería e historial por Producto. Pide conexión: es solo del servidor.</summary>
public static class RutasDeInventario
{
    /// <summary>Margen sobre el precio de la Unidad base: (precio − costo) ÷ precio.</summary>
    private static MargenDeLinea Margen(Producto producto, decimal costoNuevo)
    {
        decimal? margen(decimal? costo) => producto.Precio is > 0 && costo is { } c ? Math.Round((producto.Precio.Value - c) / producto.Precio.Value, 4) : null;
        var antes = margen(producto.Costo);
        var despues = margen(costoNuevo);
        return new MargenDeLinea(producto.Id, producto.Nombre, producto.Costo, costoNuevo, producto.Precio, antes, despues,
            antes is { } a && despues is { } d && d < a);
    }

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

        // Ajuste con motivo fijo, valuado al Costo del momento. El Conteo físico manda lo contado; los demás, cuánto cambia.
        negocio.MapPost("/productos/{productoId:guid}/ajustes", async (Guid negocioId, Guid productoId, PedidoAjuste pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Motivo is not ("conteo" or "merma" or "dano" or "robo" or "consumo" or "devolucionProveedor" or "otro"))
                return Errores.Invalido("motivo_invalido", "Elige un motivo de la lista.");
            if (pedido.Motivo == "otro" && string.IsNullOrWhiteSpace(pedido.Nota))
                return Errores.FaltanCampos(["nota"]);
            if (await repos.Productos.Obtener(negocioId, productoId) is not { } producto) return Errores.NoEncontrado("el Producto");
            if (!producto.LlevaExistencias) return Errores.Invalido("sin_existencias", $"{producto.Nombre} no lleva Existencias.");
            var cambio = pedido.Motivo == "conteo"
                ? pedido.Contado - producto.Existencias
                : pedido.Cantidad;
            if (cambio is not { } cantidad || (cantidad == 0 && pedido.Motivo != "conteo"))
                return Errores.FaltanCampos([pedido.Motivo == "conteo" ? "contado" : "cantidad"]);
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            producto = producto with { Existencias = producto.Existencias + cantidad, TieneMovimientos = true };
            var movimiento = new MovimientoInventario
            {
                Id = Guid.NewGuid(), ProductoId = productoId, Tipo = "ajuste", ReferenciaId = Guid.NewGuid(),
                Cantidad = cantidad, ExistenciasDespues = producto.Existencias, Costo = producto.Costo, Motivo = pedido.Motivo,
                Nota = string.IsNullOrWhiteSpace(pedido.Nota) ? null : pedido.Nota.Trim(),
                UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "", FechaHora = reloj.GetUtcNow(),
            };
            await repos.Productos.Guardar(negocioId, producto);
            await repos.Movimientos.Guardar(negocioId, movimiento);
            return Results.Ok(movimiento);
        }).SoloDueno();

        negocio.MapPut("/productos/{productoId:guid}/minimo", async (Guid negocioId, Guid productoId, PedidoMinimo pedido, IRepositorios repos) =>
        {
            if (pedido.Minimo is < 0) return Errores.Invalido("minimo_invalido", "El Mínimo no puede ser negativo.");
            if (await repos.Productos.Obtener(negocioId, productoId) is not { } producto) return Errores.NoEncontrado("el Producto");
            await repos.Productos.Guardar(negocioId, producto with { Minimo = pedido.Minimo });
            return Results.NoContent();
        }).SoloDueno();

        // En o bajo su Mínimo, y los negativos. Los que no llevan Existencias no alertan.
        negocio.MapGet("/productos/existencias-bajas", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Productos.Todos(negocioId))
                .Where(p => p.LlevaExistencias && (p.Existencias < 0 || (p.Minimo is { } minimo && p.Existencias <= minimo)))
                .OrderBy(p => p.Existencias - (p.Minimo ?? 0))
                .Select(p => new ProductoBajo(p.Id, p.Nombre, p.UnidadBase.Codigo, p.Existencias, p.Minimo))))
            .SoloDueno();

        // Las Entradas recientes, de la más nueva a la más vieja.
        negocio.MapGet("/entradas", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Entradas.Todos(negocioId)).Reverse().Take(100)))
            .SoloDueno();

        // Entradas del Cajero que esperan su Costo.
        negocio.MapGet("/entradas/sin-costo", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Entradas.Todos(negocioId)).Where(e => !e.Anulada && e.Lineas.Any(l => l.Costo is null)).Reverse()))
            .SoloDueno();

        // Completar el Costo: se promedia contra las Existencias y el Costo de este momento (sin contar lo que ya trajo la línea).
        negocio.MapPut("/entradas/{entradaId:guid}/costos", async (Guid negocioId, Guid entradaId, PedidoCostos pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Lineas is not { Count: > 0 }) return Errores.FaltanCampos(["lineas"]);
            if (await repos.Entradas.Obtener(negocioId, entradaId) is not { Anulada: false } entrada) return Errores.NoEncontrado("la Entrada");
            var lineas = entrada.Lineas.ToList();
            var margenes = new List<MargenDeLinea>();
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            foreach (var pedida in pedido.Lineas)
            {
                if (pedida.Indice < 0 || pedida.Indice >= lineas.Count || pedida.Costo is not { } costo || costo < 0)
                    return Errores.Invalido("linea_invalida", "Revisa la línea y su Costo.");
                var linea = lineas[pedida.Indice];
                if (linea.Costo is not null) return Errores.Invalido("ya_tiene_costo", "Esa línea ya tiene Costo.");
                var producto = (await repos.Productos.Obtener(negocioId, linea.ProductoId))!;
                var costoBase = costo / linea.Equivalencia;
                var nuevo = Existencias.CostoPromedio(producto.Existencias - linea.CantidadBase, producto.Costo, linea.CantidadBase, costoBase);
                margenes.Add(Margen(producto, nuevo));
                lineas[pedida.Indice] = linea with { Costo = costo, CostoBase = costoBase };
                await repos.Productos.Guardar(negocioId, producto with { Costo = nuevo, UltimoCosto = costoBase });
                await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
                {
                    Id = Guid.NewGuid(), ProductoId = producto.Id, Tipo = "costo", ReferenciaId = entrada.Id, Cantidad = 0,
                    ExistenciasDespues = producto.Existencias, Costo = nuevo, Nota = "Costo de la Entrada completado",
                    UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "", DeQuien = entrada.DeQuien, FechaHora = reloj.GetUtcNow(),
                });
            }
            await repos.Entradas.Guardar(negocioId, entrada with { Lineas = lineas });
            return Results.Ok(margenes);
        }).SoloDueno();

        // Anular una Entrada entera: resta sus Existencias y no recalcula el Costo hacia atrás.
        negocio.MapPost("/entradas/{entradaId:guid}/anular", async (Guid negocioId, Guid entradaId, HttpContext http, IRepositorios repos, TimeProvider reloj) =>
        {
            if (await repos.Entradas.Obtener(negocioId, entradaId) is not { } entrada) return Errores.NoEncontrado("la Entrada");
            if (entrada.Anulada) return Errores.Respuesta(StatusCodes.Status409Conflict, "ya_anulada", "La Entrada ya está anulada.");
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            foreach (var linea in entrada.Lineas)
            {
                var producto = (await repos.Productos.Obtener(negocioId, linea.ProductoId))!;
                producto = producto with { Existencias = producto.Existencias - linea.CantidadBase };
                await repos.Productos.Guardar(negocioId, producto);
                await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
                {
                    Id = Guid.NewGuid(), ProductoId = producto.Id, Tipo = "anulacionEntrada", ReferenciaId = entrada.Id,
                    Cantidad = -linea.CantidadBase, ExistenciasDespues = producto.Existencias, Costo = linea.CostoBase,
                    UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "", DeQuien = entrada.DeQuien, FechaHora = reloj.GetUtcNow(),
                });
            }
            await repos.Entradas.Guardar(negocioId, entrada with { Anulada = true });
            return Results.NoContent();
        }).SoloDueno();

        negocio.MapPut("/productos/{productoId:guid}/costo", async (Guid negocioId, Guid productoId, PedidoCosto pedido, HttpContext http,
            IRepositorios repos, TimeProvider reloj) =>
        {
            if (pedido.Costo is not { } costo || costo < 0) return Errores.FaltanCampos(["costo"]);
            if (await repos.Productos.Obtener(negocioId, productoId) is not { } producto) return Errores.NoEncontrado("el Producto");
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            await repos.Productos.Guardar(negocioId, producto with { Costo = costo });
            await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
            {
                Id = Guid.NewGuid(), ProductoId = productoId, Tipo = "costo", ReferenciaId = Guid.NewGuid(), Cantidad = 0,
                ExistenciasDespues = producto.Existencias, Costo = costo,
                Nota = producto.Costo is { } antes ? $"Costo anterior Q{antes:0.00}" : null,
                UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "", FechaHora = reloj.GetUtcNow(),
            });
            return Results.NoContent();
        }).SoloDueno();

        negocio.MapPut("/productos/{productoId:guid}/precio", async (Guid negocioId, Guid productoId, PedidoPrecio pedido, IRepositorios repos) =>
        {
            if (pedido.Precio is not > 0) return Errores.FaltanCampos(["precio"]);
            if (await repos.Productos.Obtener(negocioId, productoId) is not { } producto) return Errores.NoEncontrado("el Producto");
            await repos.Productos.Guardar(negocioId, producto with { Precio = pedido.Precio });
            return Results.NoContent();
        }).SoloDueno();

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
