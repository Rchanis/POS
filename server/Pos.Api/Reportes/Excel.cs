using System.Globalization;
using System.IO.Compression;
using System.Security;
using System.Text;

namespace Pos.Api.Reportes;

/// <summary>Una hoja del libro: su nombre y sus filas. Cada celda es texto, número, fecha o vacía.</summary>
public sealed record HojaExcel(string Nombre, IReadOnlyList<IReadOnlyList<object?>> Filas);

/// <summary>
/// Escribe un libro .xlsx mínimo (Office Open XML) sin dependencias: texto en línea, números y fechas como texto ISO.
/// Alcanza para descargar reportes y exportaciones que se abren en Excel, Google Sheets o LibreOffice.
/// </summary>
public static class Excel
{
    public const string TipoMime = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    public static IResult Archivo(string nombre, params HojaExcel[] hojas) =>
        Results.File(Libro(hojas), TipoMime, nombre.EndsWith(".xlsx") ? nombre : nombre + ".xlsx");

    public static byte[] Libro(params HojaExcel[] hojas)
    {
        using var memoria = new MemoryStream();
        using (var zip = new ZipArchive(memoria, ZipArchiveMode.Create, leaveOpen: true))
        {
            Escribir(zip, "[Content_Types].xml",
                """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>"""
                + string.Concat(hojas.Select((_, i) => $"""<Override PartName="/xl/worksheets/sheet{i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"""))
                + "</Types>");
            Escribir(zip, "_rels/.rels",
                """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>""");
            Escribir(zip, "xl/workbook.xml",
                """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>"""
                + string.Concat(hojas.Select((h, i) => $"""<sheet name="{Xml(NombreDeHoja(h.Nombre))}" sheetId="{i + 1}" r:id="rId{i + 1}"/>"""))
                + "</sheets></workbook>");
            Escribir(zip, "xl/_rels/workbook.xml.rels",
                """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"""
                + string.Concat(hojas.Select((_, i) => $"""<Relationship Id="rId{i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet{i + 1}.xml"/>"""))
                + "</Relationships>");
            for (var i = 0; i < hojas.Length; i++) Escribir(zip, $"xl/worksheets/sheet{i + 1}.xml", Hoja(hojas[i]));
        }
        return memoria.ToArray();
    }

    private static string Hoja(HojaExcel hoja)
    {
        var xml = new StringBuilder("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>""");
        for (var f = 0; f < hoja.Filas.Count; f++)
        {
            xml.Append($"<row r=\"{f + 1}\">");
            var fila = hoja.Filas[f];
            for (var c = 0; c < fila.Count; c++)
            {
                var referencia = Columna(c) + (f + 1);
                switch (fila[c])
                {
                    case null:
                        break;
                    case decimal or int or long or double:
                        xml.Append($"<c r=\"{referencia}\"><v>{Convert.ToString(fila[c], CultureInfo.InvariantCulture)}</v></c>");
                        break;
                    case bool b:
                        xml.Append($"<c r=\"{referencia}\" t=\"inlineStr\"><is><t>{(b ? "Sí" : "No")}</t></is></c>");
                        break;
                    case DateTimeOffset momento:
                        xml.Append($"<c r=\"{referencia}\" t=\"inlineStr\"><is><t>{momento.ToOffset(TimeSpan.FromHours(-6)):yyyy-MM-dd HH:mm}</t></is></c>");
                        break;
                    case var otro:
                        xml.Append($"<c r=\"{referencia}\" t=\"inlineStr\"><is><t xml:space=\"preserve\">{Xml(Convert.ToString(otro, CultureInfo.InvariantCulture) ?? "")}</t></is></c>");
                        break;
                }
            }
            xml.Append("</row>");
        }
        return xml.Append("</sheetData></worksheet>").ToString();
    }

    private static string Columna(int indice)
    {
        var nombre = "";
        for (var n = indice + 1; n > 0; n = (n - 1) / 26) nombre = (char)('A' + (n - 1) % 26) + nombre;
        return nombre;
    }

    /// <summary>Excel no acepta ciertos caracteres ni más de 31 letras en el nombre de una hoja.</summary>
    private static string NombreDeHoja(string nombre)
    {
        var limpio = new string(nombre.Where(c => !"[]:*?/\\".Contains(c)).ToArray());
        return limpio.Length > 31 ? limpio[..31] : limpio;
    }

    private static string Xml(string texto) => SecurityElement.Escape(texto);

    private static void Escribir(ZipArchive zip, string ruta, string contenido)
    {
        using var flujo = zip.CreateEntry(ruta, CompressionLevel.Fastest).Open();
        flujo.Write(Encoding.UTF8.GetBytes(contenido));
    }
}
