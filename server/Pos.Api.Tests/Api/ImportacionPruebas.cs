using System.Net;
using System.Net.Http.Json;
using System.Text;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Tickets 46 y 47: importar y exportar el catálogo, una fila por forma de venta.</summary>
public class ImportacionPruebas
{
    private const string Encabezado = "Nombre,Categoría,Forma de venta,Unidad,Equivalencia,Precio,Código,Unidad de almacén,Equivalencia almacén,Costo,Existencias,Mínimo";

    private static object Csv(string contenido, Dictionary<string, string>? unidades = null, string yaExisten = "saltar") => new
    {
        archivo = Convert.ToBase64String(Encoding.UTF8.GetBytes(contenido)), nombreArchivo = "catalogo.csv", unidades, yaExisten,
    };

    private static object Xlsx(byte[] contenido, string yaExisten = "saltar") => new
    {
        archivo = Convert.ToBase64String(contenido), nombreArchivo = "catalogo.xlsx", yaExisten,
    };

    private static async Task<List<ProductoCompleto>> Productos(HttpClient dueno, NegocioConCaja negocio) =>
        (await dueno.GetFromJsonAsync<List<ProductoCompleto>>($"/negocios/{negocio.NegocioId}/productos"))!;

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_plantilla_trae_encabezados_y_ejemplos_y_se_importa_tal_cual(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";

        var plantilla = await dueno.GetAsync($"{n}/catalogo/plantilla");
        var bytes = await plantilla.Content.ReadAsByteArrayAsync();
        var resultado = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Xlsx(bytes))).Content.ReadFromJsonAsync<ResultadoImportacion>();

        var hoja = await ReportesPruebas.TextoDeLaHoja(new HttpResponseMessage { Content = new ByteArrayContent(bytes) });
        Assert.Contains("Forma de venta", hoja);
        Assert.Equal((3, 3, 0), (resultado!.Creados, resultado.CategoriasCreadas, resultado.ConError));
        var tubo = (await Productos(dueno, negocio)).Single(p => p.Nombre.StartsWith("Tubo"));
        Assert.Equal(("m", 12m, 6m, 70m), (tubo.UnidadBase.Codigo, tubo.Precio, tubo.Presentaciones.Single().Equivalencia, tubo.Presentaciones[0].Precio));
        var existencias = (await dueno.GetFromJsonAsync<List<ProductoImportado>>($"{n}/productos"))!.Single(p => p.Nombre.StartsWith("Tubo"));
        Assert.Equal((60m, 8m), (existencias.Existencias, existencias.Costo));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_vista_previa_marca_las_filas_con_error_y_pregunta_una_vez_por_cada_palabra_desconocida(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var csv = $"""
            {Encabezado}
            Cable 12,Eléctrico,,mts,1,6.5,,,,,,
            Cemento,Construcción,,bolsa,1,85,,,,,,
            Cal,Construcción,,bolsa,1,40,,,,,,
            Alambre,,,lb.,1,abc,,,,,,
            Tornillo,,,pza,1,0.5,,,,,,
            """;

        var vista = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar/vista-previa", Csv(csv))).Content.ReadFromJsonAsync<VistaPreviaImportacion>();
        var conBolsa = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar/vista-previa", Csv(csv, new() { ["bolsa"] = "+" })))
            .Content.ReadFromJsonAsync<VistaPreviaImportacion>();
        var importar = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Csv(csv, new() { ["bolsa"] = "+" })))
            .Content.ReadFromJsonAsync<ResultadoImportacion>();
        var errores = await dueno.PostAsJsonAsync($"{n}/catalogo/importar/errores", Csv(csv, new() { ["bolsa"] = "+" }));

        Assert.Equal(["bolsa"], vista!.PalabrasDesconocidas);
        Assert.Equal([3, 4, 5], vista.Errores.Select(e => e.Fila));
        Assert.Empty(conBolsa!.PalabrasDesconocidas);
        Assert.Equal([5], conBolsa.Errores.Select(e => e.Fila));
        Assert.Equal((4, 1, 1), (importar!.Creados, importar.ConError, importar.UnidadesCreadas));
        var productos = await Productos(dueno, negocio);
        Assert.Equal("m", productos.Single(p => p.Nombre == "Cable 12").UnidadBase.Codigo);
        Assert.Equal("bol", productos.Single(p => p.Nombre == "Cemento").UnidadBase.Codigo);
        var hoja = await ReportesPruebas.TextoDeLaHoja(errores);
        Assert.Contains("Alambre", hoja);
        Assert.Contains("no es válido", hoja);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Los_que_ya_existen_se_saltan_o_se_actualizan_sin_tocar_existencias(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var lija = await api.CrearProducto(dueno, negocio.Sembrado, "Lija", "pza", 3m);
        await dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = lija.Id, unidad = "pza", cantidad = 10m, costo = 1m } } });
        var csv = $"{Encabezado}\nLija,,,pza,1,4.50,,,,2,999,\n";

        var vista = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar/vista-previa", Csv(csv))).Content.ReadFromJsonAsync<VistaPreviaImportacion>();
        var saltar = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Csv(csv, yaExisten: "saltar"))).Content.ReadFromJsonAsync<ResultadoImportacion>();
        var precioTrasSaltar = (await Productos(dueno, negocio)).Single().Precio;
        var actualizar = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Csv(csv, yaExisten: "actualizar"))).Content.ReadFromJsonAsync<ResultadoImportacion>();

        Assert.Equal("yaExiste", vista!.Productos.Single().Estado);
        Assert.Equal((1, 3m), (saltar!.Saltados, precioTrasSaltar));
        Assert.Equal(1, actualizar!.Actualizados);
        var despues = (await dueno.GetFromJsonAsync<List<ProductoImportado>>($"{n}/productos"))!.Single();
        Assert.Equal((4.50m, 10m, 1m), (despues.Precio, despues.Existencias, despues.Costo));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Aguanta_miles_de_filas(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var csv = new StringBuilder(Encabezado + "\n");
        for (var i = 1; i <= 2000; i++) csv.Append($"Producto {i},Varios,,pza,1,{i % 50 + 1},CB{i:00000},,,,,\n");

        var resultado = await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/catalogo/importar", Csv(csv.ToString())))
            .Content.ReadFromJsonAsync<ResultadoImportacion>();

        Assert.Equal((2000, 1), (resultado!.Creados, resultado.CategoriasCreadas));
        Assert.Equal(2000, (await Productos(dueno, negocio)).Count);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Exportar_trae_el_mismo_formato_con_costo_y_existencias_y_reimportarlo_sin_cambios_no_altera_nada(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var plantilla = await (await dueno.GetAsync($"{n}/catalogo/plantilla")).Content.ReadAsByteArrayAsync();
        await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Xlsx(plantilla));
        var antes = await dueno.GetStringAsync($"{n}/productos");

        var exportado = await dueno.GetAsync($"{n}/catalogo/exportar");
        var bytes = await exportado.Content.ReadAsByteArrayAsync();
        var reimportar = await (await dueno.PostAsJsonAsync($"{n}/catalogo/importar", Xlsx(bytes, "actualizar"))).Content.ReadFromJsonAsync<ResultadoImportacion>();

        var hoja = await ReportesPruebas.TextoDeLaHoja(new HttpResponseMessage { Content = new ByteArrayContent(bytes) });
        Assert.Contains("Existencias", hoja);
        Assert.Contains("<v>60</v>", hoja);
        Assert.Equal((0, 3, 0), (reimportar!.Actualizados, reimportar.SinCambios, reimportar.ConError));
        Assert.Equal(antes, await dueno.GetStringAsync($"{n}/productos"));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_importa(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, _) = await api.NegocioConCaja();
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        var respuesta = await luis.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/catalogo/importar", Csv($"{Encabezado}\nLija,,,pza,1,3,,,,,,\n"));

        Assert.Equal(HttpStatusCode.Forbidden, respuesta.StatusCode);
    }
}

public sealed record ResultadoImportacion(int Creados, int Actualizados, int SinCambios, int Saltados, int ConError, int CategoriasCreadas, int UnidadesCreadas);

public sealed record FilaConErrorDeImportacion(int Fila, string Motivo);

public sealed record ProductoDeImportacion(string Nombre, string Estado);

public sealed record VistaPreviaImportacion(int Nuevos, int YaExisten, List<ProductoDeImportacion> Productos, List<FilaConErrorDeImportacion> Errores, List<string> PalabrasDesconocidas);

public sealed record ProductoImportado(Guid Id, string Nombre, decimal? Precio, decimal Existencias, decimal? Costo);
