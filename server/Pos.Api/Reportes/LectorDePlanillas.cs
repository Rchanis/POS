using System.Globalization;
using System.IO.Compression;
using System.Text;
using System.Xml.Linq;

namespace Pos.Api.Reportes;

/// <summary>Una fila leída de una planilla: su número (como lo ve el Dueño en Excel) y sus celdas en orden.</summary>
public sealed record FilaLeida(int Numero, IReadOnlyList<string> Celdas);

/// <summary>Lee la primera hoja de un .xlsx o un .csv como texto. Las fórmulas se leen por su último valor.</summary>
public static class LectorDePlanillas
{
    public static List<FilaLeida> Leer(byte[] archivo, string nombre) =>
        nombre.EndsWith(".csv", StringComparison.OrdinalIgnoreCase) || nombre.EndsWith(".txt", StringComparison.OrdinalIgnoreCase)
            ? Csv(archivo)
            : Xlsx(archivo);

    private static readonly XNamespace Principal = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
    private static readonly XNamespace Relaciones = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
    private static readonly XNamespace PaqueteRelaciones = "http://schemas.openxmlformats.org/package/2006/relationships";

    public static List<FilaLeida> Xlsx(byte[] archivo)
    {
        using var zip = new ZipArchive(new MemoryStream(archivo));
        XDocument? Documento(string ruta) => zip.GetEntry(ruta) is { } entrada ? XDocument.Load(entrada.Open()) : null;

        var compartidos = Documento("xl/sharedStrings.xml")?.Root?.Elements(Principal + "si")
            .Select(si => string.Concat(si.Descendants(Principal + "t").Select(t => t.Value))).ToList() ?? [];

        // La primera hoja según el libro (no siempre se llama sheet1.xml).
        var rutaHoja = "xl/worksheets/sheet1.xml";
        var libro = Documento("xl/workbook.xml");
        var idHoja = libro?.Root?.Element(Principal + "sheets")?.Elements(Principal + "sheet").FirstOrDefault()?.Attribute(Relaciones + "id")?.Value;
        var destino = Documento("xl/_rels/workbook.xml.rels")?.Root?.Elements(PaqueteRelaciones + "Relationship")
            .FirstOrDefault(r => r.Attribute("Id")?.Value == idHoja)?.Attribute("Target")?.Value;
        if (destino is not null) rutaHoja = destino.StartsWith('/') ? destino.TrimStart('/') : "xl/" + destino;

        var hoja = Documento(rutaHoja) ?? throw new FormatException("El archivo no tiene hojas.");
        var filas = new List<FilaLeida>();
        var numero = 0;
        foreach (var fila in hoja.Descendants(Principal + "row"))
        {
            numero = int.TryParse(fila.Attribute("r")?.Value, out var r) ? r : numero + 1;
            var celdas = new List<string>();
            foreach (var celda in fila.Elements(Principal + "c"))
            {
                var columna = Columna(celda.Attribute("r")?.Value) ?? celdas.Count;
                while (celdas.Count < columna) celdas.Add("");
                var valor = celda.Element(Principal + "v")?.Value;
                var texto = celda.Attribute("t")?.Value switch
                {
                    "s" => int.TryParse(valor, out var i) && i < compartidos.Count ? compartidos[i] : "",
                    "inlineStr" => string.Concat(celda.Descendants(Principal + "t").Select(t => t.Value)),
                    "b" => valor == "1" ? "Sí" : "No",
                    _ => valor ?? "",
                };
                celdas.Add(texto.Trim());
            }
            filas.Add(new FilaLeida(numero, celdas));
        }
        return filas;
    }

    /// <summary>"C12" → 2.</summary>
    private static int? Columna(string? referencia)
    {
        if (string.IsNullOrEmpty(referencia)) return null;
        var n = 0;
        foreach (var c in referencia.TakeWhile(char.IsLetter)) n = n * 26 + (char.ToUpperInvariant(c) - 'A' + 1);
        return n - 1;
    }

    /// <summary>CSV con coma o punto y coma (Excel en español usa ";"), comillas y saltos de línea dentro de comillas.</summary>
    public static List<FilaLeida> Csv(byte[] archivo)
    {
        var texto = new UTF8Encoding(false).GetString(archivo).TrimStart('﻿');
        var primeraLinea = texto.Split('\n')[0];
        var separador = primeraLinea.Count(c => c == ';') > primeraLinea.Count(c => c == ',') ? ';' : ',';
        var filas = new List<FilaLeida>();
        var celdas = new List<string>();
        var actual = new StringBuilder();
        var entreComillas = false;
        var numero = 1;
        void CerrarCelda() { celdas.Add(actual.ToString().Trim()); actual.Clear(); }
        void CerrarFila()
        {
            CerrarCelda();
            if (celdas.Any(c => c.Length > 0)) filas.Add(new FilaLeida(numero, celdas));
            celdas = [];
            numero++;
        }
        for (var i = 0; i < texto.Length; i++)
        {
            var c = texto[i];
            if (entreComillas)
            {
                if (c == '"' && i + 1 < texto.Length && texto[i + 1] == '"') { actual.Append('"'); i++; }
                else if (c == '"') entreComillas = false;
                else actual.Append(c);
            }
            else if (c == '"') entreComillas = true;
            else if (c == separador) CerrarCelda();
            else if (c == '\n') CerrarFila();
            else if (c != '\r') actual.Append(c);
        }
        if (actual.Length > 0 || celdas.Count > 0) CerrarFila();
        return filas;
    }

    /// <summary>Un número escrito como sea: "12.50", "Q12.50", "1,250.00", "12,5".</summary>
    public static decimal? Numero(string? texto)
    {
        if (string.IsNullOrWhiteSpace(texto)) return null;
        var limpio = texto.Trim().TrimStart('Q', 'q').Replace(" ", "");
        if (limpio.Contains(',') && limpio.Contains('.')) limpio = limpio.Replace(",", "");
        else if (limpio.Contains(',')) limpio = limpio.Replace(',', '.');
        return decimal.TryParse(limpio, NumberStyles.Number | NumberStyles.AllowExponent, CultureInfo.InvariantCulture, out var n) ? n : null;
    }
}
