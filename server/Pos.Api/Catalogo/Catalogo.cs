using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Catalogo;

public sealed record PedidoPresentacion(Guid? Id, string? Nombre, string? Unidad, decimal? Equivalencia, decimal? Precio, string? Codigo);

/// <summary>Lo que el Dueño manda al crear o editar un Producto. Al editar, lo que no viene se queda como estaba.</summary>
public sealed record PedidoProducto(
    string? Nombre, string? UnidadBase, decimal? Precio, string? Codigo,
    List<PedidoPresentacion>? Presentaciones, UnidadAlmacen? UnidadAlmacen,
    bool? PrecioAlVender = null, decimal? PrecioSugerido = null,
    Guid? CategoriaId = null, string? Color = null, string? Foto = null, bool? LlevaExistencias = null);

/// <summary>Reglas del catálogo: validar y armar Productos con sus Presentaciones y unidades.</summary>
public sealed class Catalogo(IRepositorios repos)
{
    /// <summary>Crea (sin <paramref name="actual"/>) o edita un Producto. Devuelve el Producto o el error para la API.</summary>
    public async Task<(Producto? Producto, IResult? Error)> Armar(Guid negocioId, Producto? actual, PedidoProducto pedido)
    {
        var nombre = pedido.Nombre ?? actual?.Nombre;
        var codigoUnidad = pedido.UnidadBase ?? actual?.UnidadBase.Codigo;
        var precio = pedido.Precio ?? actual?.Precio;
        var precioAlVender = pedido.PrecioAlVender ?? actual?.PrecioAlVender ?? false;
        var precioSugerido = pedido.PrecioAlVender is null && pedido.PrecioSugerido is null ? actual?.PrecioSugerido : pedido.PrecioSugerido;
        var faltan = new List<string>();
        if (string.IsNullOrWhiteSpace(nombre)) faltan.Add("nombre");
        if (string.IsNullOrWhiteSpace(codigoUnidad)) faltan.Add("unidadBase");
        if (precio is null && !precioAlVender) faltan.Add("precio");
        if (faltan.Count > 0) return (null, Errores.FaltanCampos(faltan));
        if (precio < 0 || precioSugerido < 0) return (null, Errores.Invalido("precio_invalido", "El precio no puede ser negativo."));

        var unidades = await Unidades(negocioId);
        if (!unidades.TryGetValue(codigoUnidad!, out var unidadBase))
            return (null, Errores.Invalido("unidad_desconocida", $"No existe la unidad \"{codigoUnidad}\"."));
        if (actual is { TieneMovimientos: true } && actual.UnidadBase.Codigo != unidadBase.Codigo)
            return (null, Errores.Invalido("unidad_base_fija", "La Unidad base no se puede cambiar: el Producto ya tiene movimientos."));

        var presentaciones = actual?.Presentaciones ?? [];
        if (pedido.Presentaciones is not null)
        {
            presentaciones = [];
            foreach (var p in pedido.Presentaciones)
            {
                if (string.IsNullOrWhiteSpace(p.Unidad) || !unidades.TryGetValue(p.Unidad, out var unidad))
                    return (null, Errores.Invalido("unidad_desconocida", $"No existe la unidad \"{p.Unidad}\"."));
                var equivalencia = p.Equivalencia ?? Medidas.EquivalenciaEstandar(unidad.Codigo, unidadBase.Codigo);
                if (equivalencia is null or <= 0)
                    return (null, Errores.Invalido("falta_equivalencia",
                        $"Di cuántos {unidadBase.Plural} hay en una {p.Nombre ?? unidad.Nombre}."));
                presentaciones.Add(new Presentacion
                {
                    Id = p.Id ?? Guid.NewGuid(),
                    Nombre = string.IsNullOrWhiteSpace(p.Nombre) ? null : p.Nombre.Trim(),
                    Unidad = unidad,
                    Equivalencia = equivalencia.Value,
                    // Sin precio se toma el sugerido: precio base × Equivalencia.
                    Precio = p.Precio ?? Math.Round((precio ?? 0) * equivalencia.Value, 2, MidpointRounding.AwayFromZero),
                    Codigo = string.IsNullOrWhiteSpace(p.Codigo) ? null : p.Codigo.Trim(),
                });
            }
        }

        var categoriaId = pedido.CategoriaId ?? actual?.CategoriaId;
        if (pedido.CategoriaId is { } nueva && await repos.Categorias.Obtener(negocioId, nueva) is null)
            return (null, Errores.Invalido("categoria_desconocida", "Esa categoría no existe."));

        var almacen = pedido.UnidadAlmacen ?? actual?.UnidadAlmacen;
        if (almacen is not null && (string.IsNullOrWhiteSpace(almacen.Nombre) || almacen.Equivalencia <= 0))
            return (null, Errores.Invalido("unidad_almacen_invalida", "La Unidad de almacén necesita nombre y Equivalencia."));

        return (new Producto
        {
            Id = actual?.Id ?? Guid.NewGuid(),
            Nombre = nombre!.Trim(),
            UnidadBase = unidadBase,
            Precio = precio,
            Codigo = pedido.Codigo is null ? actual?.Codigo : string.IsNullOrWhiteSpace(pedido.Codigo) ? null : pedido.Codigo.Trim(),
            Presentaciones = presentaciones,
            UnidadAlmacen = almacen,
            CategoriaId = categoriaId,
            Color = pedido.Color ?? actual?.Color,
            Foto = pedido.Foto ?? actual?.Foto,
            PrecioAlVender = precioAlVender,
            PrecioSugerido = precioSugerido,
            TieneMovimientos = actual?.TieneMovimientos ?? false,
            Existencias = actual?.Existencias ?? 0,
            Costo = actual?.Costo,
            UltimoCosto = actual?.UltimoCosto,
            LlevaExistencias = pedido.LlevaExistencias ?? actual?.LlevaExistencias ?? true,
            Minimo = actual?.Minimo,
            // Editarlo en el editor lo da por completo.
            AltaRapida = false,
        }, null);
    }

    /// <summary>Las predefinidas y las propias del Negocio, por código.</summary>
    public async Task<Dictionary<string, UnidadMedida>> Unidades(Guid negocioId)
    {
        var unidades = Medidas.Predefinidas.ToDictionary(u => u.Codigo);
        foreach (var propia in await repos.Unidades.Todos(negocioId)) unidades.TryAdd(propia.Codigo, propia.ComoUnidad());
        return unidades;
    }
}
