using System.Globalization;
using System.Text;
using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Reportes;
using Pos.Api.Repositorios;

namespace Pos.Api.Catalogo;

/// <summary>
/// Lo que manda la app para importar: el archivo en base64, su nombre (.xlsx o .csv), qué hacer con cada palabra de unidad
/// desconocida (el código de una unidad, o "+" para crearla como Unidad propia) y qué hacer con los que ya existen.
/// </summary>
public sealed record PedidoImportacion(string? Archivo, string? NombreArchivo, Dictionary<string, string>? Unidades, string? YaExisten);

public sealed record FilaConError(int Fila, string Motivo);

public sealed record ProductoAImportar(string Nombre, List<int> Filas, string Estado);

public sealed record VistaPrevia(
    int Filas, int Nuevos, int YaExisten, int ConError, List<ProductoAImportar> Productos, List<FilaConError> Errores, List<string> PalabrasDesconocidas);

public sealed record ResultadoImportacion(int Creados, int Actualizados, int SinCambios, int Saltados, int ConError, int CategoriasCreadas, int UnidadesCreadas);

/// <summary>
/// Tickets 46 y 47: la planilla del catálogo, una fila por forma de venta. La fila sin "Forma de venta" es la Unidad base;
/// las demás del mismo Producto son sus Presentaciones. Exportar e importar usan el mismo formato.
/// </summary>
public static class Importacion
{
    public static readonly string[] Encabezados =
        ["Nombre", "Categoría", "Forma de venta", "Unidad", "Equivalencia", "Precio", "Código", "Unidad de almacén", "Equivalencia almacén", "Costo", "Existencias", "Mínimo"];

    private static readonly IReadOnlyList<object?>[] Ejemplos =
    [
        ["Tubo PVC 1/2\"", "Plomería", null, "m", 1m, 12m, "7501001", "pieza", 6m, 8m, 60m, 12m],
        ["Tubo PVC 1/2\"", "Plomería", "Pieza de 6 m", "pza", 6m, 70m, "7501002", null, null, null, null, null],
        ["Clavo 2\"", "Ferretería", null, "lb", 1m, 8m, null, "caja", 50m, 5m, 200m, 25m],
        ["Refresco 600 ml", "Bebidas", null, "pza", 1m, 10m, "7501055", "fardo", 24m, 7m, 48m, 12m],
        ["Refresco 600 ml", "Bebidas", "Fardo de 24", "pza", 24m, 216m, "7501056", null, null, null, null, null],
    ];

    /// <summary>Abreviaturas y nombres comunes de las Unidades predefinidas.</summary>
    private static readonly Dictionary<string, string> Alias = new()
    {
        ["pz"] = "pza", ["pzs"] = "pza", ["pzas"] = "pza", ["unidad"] = "pza", ["unidades"] = "pza", ["und"] = "pza", ["u"] = "pza", ["c/u"] = "pza",
        ["mt"] = "m", ["mts"] = "m", ["mtr"] = "m", ["mtrs"] = "m",
        ["cms"] = "cm", ["ft"] = "pie", ["pulg"] = "plg", ["in"] = "plg",
        ["kgs"] = "kg", ["kilogramo"] = "kg", ["kilogramos"] = "kg",
        ["lbs"] = "lb", ["oz."] = "oz", ["onz"] = "oz", ["gr"] = "g", ["grs"] = "g", ["gms"] = "g",
        ["lt"] = "l", ["lts"] = "l", ["ltr"] = "l", ["ltrs"] = "l", ["galon"] = "gal", ["galones"] = "gal", ["quintal"] = "qq",
    };

    public static HojaExcel Plantilla() => new("Catálogo", [Encabezados, .. Ejemplos]);

    public static string Normal(string texto)
    {
        var descompuesto = texto.Trim().ToLowerInvariant().Normalize(NormalizationForm.FormD);
        return new string(descompuesto.Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark).ToArray())
            .Normalize(NormalizationForm.FormC);
    }

    private sealed record Fila(int Numero, IReadOnlyList<string> Celdas, Dictionary<string, string> Valores)
    {
        public string this[string columna] => Valores.GetValueOrDefault(columna, "");
    }

    private sealed record Grupo(string Nombre, List<Fila> Filas)
    {
        public List<string> Errores { get; } = [];
        public Producto? Producto { get; set; }
        public Producto? Existente { get; set; }
        public string? Categoria { get; set; }
        public decimal? Existencias { get; set; }
        public decimal? Costo { get; set; }
    }

    private sealed record Analisis(List<FilaLeida> Leidas, List<Grupo> Grupos, List<FilaConError> SinProducto, List<string> Desconocidas);

    private static async Task<Analisis> Analizar(IRepositorios repos, Catalogo catalogo, Guid negocioId, PedidoImportacion pedido)
    {
        var archivo = Convert.FromBase64String(pedido.Archivo!);
        var leidas = LectorDePlanillas.Leer(archivo, pedido.NombreArchivo ?? "catalogo.xlsx");
        if (leidas.Count == 0) throw new FormatException("El archivo está vacío.");
        var columnas = leidas[0].Celdas.Select(Normal).ToList();
        var faltan = new[] { "Nombre", "Unidad", "Precio" }.Where(e => !columnas.Contains(Normal(e))).ToList();
        if (faltan.Count > 0) throw new FormatException($"Faltan las columnas: {string.Join(", ", faltan)}.");

        var filas = leidas.Skip(1).Select(l => new Fila(l.Numero, l.Celdas, Encabezados.ToDictionary(e => e,
            e => columnas.IndexOf(Normal(e)) is >= 0 and var i && i < l.Celdas.Count ? l.Celdas[i] : ""))).ToList();
        var sinProducto = filas.Where(f => string.IsNullOrWhiteSpace(f["Nombre"])).Select(f => new FilaConError(f.Numero, "Falta el nombre.")).ToList();
        var grupos = filas.Where(f => !string.IsNullOrWhiteSpace(f["Nombre"]))
            .GroupBy(f => Normal(f["Nombre"]))
            .Select(g => new Grupo(g.First()["Nombre"].Trim(), g.ToList()))
            .ToList();

        var unidades = await catalogo.Unidades(negocioId);
        var porPalabra = new Dictionary<string, UnidadMedida>();
        foreach (var u in unidades.Values)
            foreach (var palabra in new[] { u.Codigo, u.Nombre, u.Plural }) porPalabra.TryAdd(Normal(palabra), u);
        var mapeo = (pedido.Unidades ?? []).ToDictionary(p => Normal(p.Key), p => p.Value);
        var desconocidas = new SortedSet<string>();
        UnidadMedida? Unidad(string texto)
        {
            var palabra = Normal(texto);
            var sinPunto = palabra.TrimEnd('.');
            if (porPalabra.TryGetValue(palabra, out var u) || porPalabra.TryGetValue(sinPunto, out u)) return u;
            if (Alias.TryGetValue(palabra, out var codigo) || Alias.TryGetValue(sinPunto, out codigo)) return unidades[codigo];
            if (mapeo.TryGetValue(palabra, out var elegido))
            {
                if (elegido == "+") return UnidadPropiaNueva(palabra, unidades);
                if (unidades.TryGetValue(elegido, out u)) return u;
            }
            desconocidas.Add(palabra);
            return null;
        }

        var existentes = await repos.Productos.Todos(negocioId);
        var porCodigo = new Dictionary<string, Producto>();
        foreach (var p in existentes)
            foreach (var codigo in new[] { p.Codigo }.Concat(p.Presentaciones.Select(x => x.Codigo)).OfType<string>())
                porCodigo.TryAdd(codigo, p);
        var porNombre = existentes.GroupBy(p => Normal(p.Nombre)).ToDictionary(g => g.Key, g => g.First());

        foreach (var grupo in grupos) ArmarProducto(grupo, Unidad, porCodigo, porNombre);
        return new Analisis(leidas, grupos, sinProducto, desconocidas.ToList());
    }

    /// <summary>Una palabra que el Dueño pidió crear como Unidad propia: abreviatura de hasta 3 letras que no choque.</summary>
    private static UnidadMedida UnidadPropiaNueva(string palabra, Dictionary<string, UnidadMedida> unidades)
    {
        var existente = unidades.Values.FirstOrDefault(u => Normal(u.Nombre) == palabra);
        if (existente is not null) return existente;
        var letras = new string(palabra.Where(char.IsLetterOrDigit).ToArray());
        var codigo = letras.Length <= 3 ? letras : letras[..3];
        for (var i = 2; unidades.ContainsKey(codigo); i++) codigo = (letras.Length >= 2 ? letras[..2] : letras) + i;
        var nueva = new UnidadMedida(codigo, palabra, palabra.EndsWith('s') ? palabra : palabra + "s", 0);
        unidades[codigo] = nueva;
        return nueva;
    }

    private static void ArmarProducto(Grupo grupo, Func<string, UnidadMedida?> unidad, Dictionary<string, Producto> porCodigo,
        Dictionary<string, Producto> porNombre)
    {
        var bases = grupo.Filas.Where(f => string.IsNullOrWhiteSpace(f["Forma de venta"])).ToList();
        if (bases.Count != 1)
        {
            grupo.Errores.Add(bases.Count == 0 ? "Falta la fila de la Unidad base (sin \"Forma de venta\")." : "Tiene más de una fila de Unidad base.");
            return;
        }
        var fila = bases[0];
        var unidadBase = unidad(fila["Unidad"]);
        if (unidadBase is null) grupo.Errores.Add($"No se reconoce la unidad \"{fila["Unidad"]}\".");
        var precio = LectorDePlanillas.Numero(fila["Precio"]);
        if (precio < 0 || (precio is null && !string.IsNullOrWhiteSpace(fila["Precio"])))
            grupo.Errores.Add($"El precio \"{fila["Precio"]}\" no es válido.");
        decimal? Opcional(string columna)
        {
            if (string.IsNullOrWhiteSpace(fila[columna])) return null;
            var n = LectorDePlanillas.Numero(fila[columna]);
            if (n is null) grupo.Errores.Add($"\"{fila[columna]}\" no es un número en {columna}.");
            return n;
        }
        var costo = Opcional("Costo");
        var existencias = Opcional("Existencias");
        var minimo = Opcional("Mínimo");
        UnidadAlmacen? almacen = null;
        if (!string.IsNullOrWhiteSpace(fila["Unidad de almacén"]))
        {
            var equivalencia = Opcional("Equivalencia almacén");
            if (equivalencia is null or <= 0) grupo.Errores.Add("La Unidad de almacén necesita su Equivalencia.");
            else
            {
                var nombre = fila["Unidad de almacén"].Trim();
                almacen = new UnidadAlmacen(nombre, nombre.EndsWith('s') ? nombre : nombre + "s", equivalencia.Value);
            }
        }

        var presentaciones = new List<Presentacion>();
        foreach (var p in grupo.Filas.Where(f => f != fila))
        {
            var u = unidad(p["Unidad"]);
            if (u is null) { grupo.Errores.Add($"Fila {p.Numero}: no se reconoce la unidad \"{p["Unidad"]}\"."); continue; }
            var equivalencia = LectorDePlanillas.Numero(p["Equivalencia"])
                ?? (unidadBase is null ? null : Medidas.EquivalenciaEstandar(u.Codigo, unidadBase.Codigo));
            if (equivalencia is null or <= 0) { grupo.Errores.Add($"Fila {p.Numero}: falta la Equivalencia en {unidadBase?.Plural ?? "la Unidad base"}."); continue; }
            var precioPresentacion = string.IsNullOrWhiteSpace(p["Precio"])
                ? Math.Round((precio ?? 0) * equivalencia.Value, 2, MidpointRounding.AwayFromZero)
                : LectorDePlanillas.Numero(p["Precio"]);
            if (precioPresentacion is null or < 0) { grupo.Errores.Add($"Fila {p.Numero}: el precio \"{p["Precio"]}\" no es válido."); continue; }
            var forma = p["Forma de venta"].Trim();
            presentaciones.Add(new Presentacion
            {
                // Una forma que se llama igual que su unidad ("pieza") no lleva nombre propio.
                Id = Guid.NewGuid(), Nombre = Normal(forma) == Normal(u.Nombre) || Normal(forma) == Normal(u.Codigo) ? null : forma, Unidad = u, Equivalencia = equivalencia.Value,
                Precio = precioPresentacion.Value, Codigo = string.IsNullOrWhiteSpace(p["Código"]) ? null : p["Código"].Trim(),
            });
        }
        if (grupo.Errores.Count > 0) return;

        var codigoBase = string.IsNullOrWhiteSpace(fila["Código"]) ? null : fila["Código"].Trim();
        grupo.Existente = new[] { codigoBase }.Concat(presentaciones.Select(p => p.Codigo)).OfType<string>()
            .Select(c => porCodigo.GetValueOrDefault(c)).FirstOrDefault(p => p is not null)
            ?? porNombre.GetValueOrDefault(Normal(grupo.Nombre));
        if (grupo.Existente is { TieneMovimientos: true } actual && actual.UnidadBase.Codigo != unidadBase!.Codigo)
        {
            grupo.Errores.Add("La Unidad base no se puede cambiar: el Producto ya tiene movimientos.");
            return;
        }
        var anterior = grupo.Existente;
        // Sin precio solo vale si el Producto ya existe y se cobra con "Precio al vender".
        if (precio is null && !(anterior?.PrecioAlVender ?? false))
        {
            grupo.Errores.Add("Falta el precio.");
            return;
        }
        // La Unidad de almacén que no cambió conserva su plural.
        if (almacen is not null && anterior?.UnidadAlmacen is { } almacenAnterior
            && Normal(almacenAnterior.Nombre) == Normal(almacen.Nombre) && almacenAnterior.Equivalencia == almacen.Equivalencia)
            almacen = almacenAnterior;
        grupo.Categoria = string.IsNullOrWhiteSpace(fila["Categoría"]) ? null : fila["Categoría"].Trim();
        grupo.Existencias = existencias;
        grupo.Costo = costo;
        grupo.Producto = new Producto
        {
            Id = anterior?.Id ?? Guid.NewGuid(),
            Nombre = grupo.Nombre,
            UnidadBase = unidadBase!,
            Precio = precio,
            Codigo = codigoBase,
            // Las Presentaciones que ya existían conservan su id.
            Presentaciones = presentaciones.Select(p => anterior?.Presentaciones.FirstOrDefault(x =>
                x.Unidad.Codigo == p.Unidad.Codigo && x.Equivalencia == p.Equivalencia) is { } igual ? p with { Id = igual.Id } : p).ToList(),
            UnidadAlmacen = almacen,
            CategoriaId = anterior?.CategoriaId,
            Color = anterior?.Color,
            Foto = anterior?.Foto,
            PrecioAlVender = anterior?.PrecioAlVender ?? false,
            PrecioSugerido = anterior?.PrecioSugerido,
            TieneMovimientos = anterior?.TieneMovimientos ?? false,
            // Nunca cambia las Existencias ni el Costo de un Producto que ya existe.
            Existencias = anterior?.Existencias ?? 0,
            Costo = anterior?.Costo,
            UltimoCosto = anterior?.UltimoCosto,
            LlevaExistencias = anterior?.LlevaExistencias ?? true,
            Minimo = minimo ?? anterior?.Minimo,
            AltaRapida = anterior?.AltaRapida ?? false,
        };
    }

    private static List<FilaConError> ErroresDe(Analisis a) =>
        a.SinProducto.Concat(a.Grupos.Where(g => g.Errores.Count > 0)
                .SelectMany(g => g.Filas.Select(f => new FilaConError(f.Numero, string.Join(" ", g.Errores)))))
            .OrderBy(e => e.Fila).ToList();

    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var catalogo = rutas.GrupoDelNegocio().MapGroup("/catalogo").SoloDueno();

        catalogo.MapGet("/plantilla", () => Excel.Archivo("Plantilla de catálogo", Plantilla()));

        catalogo.MapPost("/importar/vista-previa", async (Guid negocioId, PedidoImportacion pedido, IRepositorios repos, Catalogo servicio) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Archivo)) return Errores.FaltanCampos(["archivo"]);
            Analisis a;
            try { a = await Analizar(repos, servicio, negocioId, pedido); }
            catch (Exception e) when (e is FormatException or InvalidDataException or System.Xml.XmlException)
            {
                return Errores.Invalido("archivo_invalido", e is FormatException ? e.Message : "No se pudo leer el archivo. Usa .xlsx o .csv.");
            }
            var buenos = a.Grupos.Where(g => g.Producto is not null).ToList();
            var errores = ErroresDe(a);
            return Results.Ok(new VistaPrevia(a.Leidas.Count - 1, buenos.Count(g => g.Existente is null), buenos.Count(g => g.Existente is not null),
                errores.Count, buenos.Select(g => new ProductoAImportar(g.Nombre, g.Filas.Select(f => f.Numero).ToList(),
                    g.Existente is null ? "nuevo" : "yaExiste")).ToList(), errores, a.Desconocidas));
        });

        // El archivo con las filas que no entraron y su motivo, para corregirlas y volver a importar.
        catalogo.MapPost("/importar/errores", async (Guid negocioId, PedidoImportacion pedido, IRepositorios repos, Catalogo servicio) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Archivo)) return Errores.FaltanCampos(["archivo"]);
            var a = await Analizar(repos, servicio, negocioId, pedido);
            var motivos = ErroresDe(a).ToDictionary(e => e.Fila, e => e.Motivo);
            var encabezado = a.Leidas[0].Celdas.Cast<object?>().Append("Motivo").ToList();
            var filas = a.Leidas.Skip(1).Where(l => motivos.ContainsKey(l.Numero))
                .Select(l => (IReadOnlyList<object?>)l.Celdas.Cast<object?>().Concat(Enumerable.Repeat<object?>("", Math.Max(0, encabezado.Count - 1 - l.Celdas.Count)))
                    .Append(motivos[l.Numero]).ToList());
            return Excel.Archivo("Filas con error", new HojaExcel("Filas con error", [encabezado, .. filas]));
        });

        catalogo.MapPost("/importar", async (Guid negocioId, PedidoImportacion pedido, HttpContext http, IRepositorios repos, Catalogo servicio,
            TimeProvider reloj) =>
        {
            if (string.IsNullOrWhiteSpace(pedido.Archivo)) return Errores.FaltanCampos(["archivo"]);
            if (pedido.YaExisten is not ("actualizar" or "saltar"))
                return Errores.Invalido("ya_existen_invalido", "Elige si los que ya existen se actualizan o se saltan.");
            Analisis a;
            try { a = await Analizar(repos, servicio, negocioId, pedido); }
            catch (Exception e) when (e is FormatException or InvalidDataException or System.Xml.XmlException)
            {
                return Errores.Invalido("archivo_invalido", e is FormatException ? e.Message : "No se pudo leer el archivo. Usa .xlsx o .csv.");
            }

            var unidadesAntes = (await servicio.Unidades(negocioId)).Keys.ToHashSet();
            var nuevasUnidades = a.Grupos.Where(g => g.Producto is not null)
                .SelectMany(g => g.Producto!.Presentaciones.Select(p => p.Unidad).Append(g.Producto.UnidadBase))
                .Where(u => !unidadesAntes.Contains(u.Codigo)).DistinctBy(u => u.Codigo).ToList();
            foreach (var u in nuevasUnidades)
                await repos.Unidades.Guardar(negocioId, new UnidadPropia { Id = Guid.NewGuid(), Codigo = u.Codigo, Nombre = u.Nombre, Plural = u.Plural, Decimales = u.Decimales });

            var categorias = (await repos.Categorias.Todos(negocioId)).GroupBy(c => Normal(c.Nombre)).ToDictionary(g => g.Key, g => g.First());
            var categoriasCreadas = 0;
            var (creados, actualizados, sinCambios, saltados) = (0, 0, 0, 0);
            var sesion = http.SesionActual();
            var usuario = await repos.Usuarios.Obtener(sesion.UsuarioId);
            var ahora = reloj.GetUtcNow();
            foreach (var g in a.Grupos.Where(g => g.Producto is not null))
            {
                if (g.Existente is not null && pedido.YaExisten == "saltar") { saltados++; continue; }
                var producto = g.Producto!;
                if (g.Categoria is { } nombreCategoria)
                {
                    if (!categorias.TryGetValue(Normal(nombreCategoria), out var categoria))
                    {
                        categoria = new Categoria { Id = Guid.NewGuid(), Nombre = nombreCategoria };
                        await repos.Categorias.Guardar(negocioId, categoria);
                        categorias[Normal(nombreCategoria)] = categoria;
                        categoriasCreadas++;
                    }
                    producto = producto with { CategoriaId = categoria.Id };
                }
                if (g.Existente is { } existente)
                {
                    if (Json.Escribir(existente) == Json.Escribir(producto)) { sinCambios++; continue; }
                    await repos.Productos.Guardar(negocioId, producto);
                    actualizados++;
                    continue;
                }
                // Un Producto nuevo arranca con las Existencias y el Costo de la planilla, como un movimiento visible en su historial.
                if (g.Existencias is { } cantidad and not 0 && producto.LlevaExistencias)
                {
                    producto = producto with { Existencias = cantidad, Costo = g.Costo, UltimoCosto = g.Costo, TieneMovimientos = true };
                    await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
                    {
                        Id = Guid.NewGuid(), ProductoId = producto.Id, Tipo = "importacion", ReferenciaId = producto.Id, Cantidad = cantidad,
                        ExistenciasDespues = cantidad, Costo = g.Costo, UsuarioId = sesion.UsuarioId, UsuarioNombre = usuario?.Nombre ?? "",
                        FechaHora = ahora,
                    });
                }
                else if (g.Costo is { } costo) producto = producto with { Costo = costo, UltimoCosto = costo };
                await repos.Productos.Guardar(negocioId, producto);
                creados++;
            }
            return Results.Ok(new ResultadoImportacion(creados, actualizados, sinCambios, saltados, ErroresDe(a).Count, categoriasCreadas, nuevasUnidades.Count));
        });

        // El catálogo en el mismo formato de la plantilla, con Costo y Existencias actuales.
        catalogo.MapGet("/exportar", async (Guid negocioId, IRepositorios repos) =>
            Excel.Archivo("Catálogo", await HojaDelCatalogo(repos, negocioId, "Catálogo")));
    }

    /// <summary>El catálogo en el formato de la plantilla, con Costo y Existencias actuales.</summary>
    public static async Task<HojaExcel> HojaDelCatalogo(IRepositorios repos, Guid negocioId, string nombre)
    {
        var categorias = (await repos.Categorias.Todos(negocioId)).ToDictionary(c => c.Id, c => c.Nombre);
        var filas = new List<IReadOnlyList<object?>> { Encabezados };
        foreach (var p in (await repos.Productos.Todos(negocioId)).OrderBy(p => p.Nombre))
        {
            var categoria = p.CategoriaId is { } id ? categorias.GetValueOrDefault(id) : null;
            filas.Add([p.Nombre, categoria, null, p.UnidadBase.Codigo, 1m, p.Precio, p.Codigo, p.UnidadAlmacen?.Nombre, p.UnidadAlmacen?.Equivalencia,
                p.Costo, p.LlevaExistencias ? p.Existencias : null, p.Minimo]);
            foreach (var x in p.Presentaciones)
                filas.Add([p.Nombre, categoria, x.Nombre ?? x.Unidad.Nombre, x.Unidad.Codigo, x.Equivalencia, x.Precio, x.Codigo, null, null, null, null, null]);
        }
        return new HojaExcel(nombre, filas);
    }
}
