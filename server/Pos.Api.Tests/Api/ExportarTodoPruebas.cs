using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 48: exportar toda la información del Negocio, una hoja por tema.</summary>
public class ExportarTodoPruebas
{
    public static async Task<Dictionary<string, string>> Hojas(HttpResponseMessage respuesta)
    {
        using var zip = new ZipArchive(new MemoryStream(await respuesta.Content.ReadAsByteArrayAsync()));
        var libro = await new StreamReader(zip.GetEntry("xl/workbook.xml")!.Open()).ReadToEndAsync();
        var nombres = System.Text.RegularExpressions.Regex.Matches(libro, "<sheet name=\"([^\"]+)\"").Select(m => System.Net.WebUtility.HtmlDecode(m.Groups[1].Value)).ToList();
        var hojas = new Dictionary<string, string>();
        for (var i = 0; i < nombres.Count; i++)
            hojas[nombres[i]] = await new StreamReader(zip.GetEntry($"xl/worksheets/sheet{i + 1}.xml")!.Open()).ReadToEndAsync();
        return hojas;
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_hoja_por_tema_con_todo_lo_del_negocio(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var lija = await api.CrearProducto(dueno, negocio.Sembrado, "Lija", "pza", 3m);
        await dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = lija.Id, unidad = "pza", cantidad = 10m, costo = 1m } } });
        await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "55551234" });
        await dueno.PostAsJsonAsync($"{n}/usuarios", new { nombre = "Luis", pin = "4821" });
        var turno = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 100m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 6m, productoId: lija.Id, cantidad: 2, precio: 3m),
            OperacionesDeTurno.Corte(turno, 106m, 106m, 0m));

        var respuesta = await dueno.GetAsync($"{n}/exportar");
        var hojas = await Hojas(respuesta);

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        Assert.Equal(["Productos", "Ventas", "Líneas de venta", "Clientes", "Movimientos de cuenta", "Inventario", "Turnos y cortes", "Usuarios"], hojas.Keys);
        Assert.Contains("Lija", hojas["Productos"]);
        Assert.Contains("C1-0001", hojas["Ventas"]);
        Assert.Contains("Doña Rosa", hojas["Clientes"]);
        Assert.Contains("entrada", hojas["Inventario"]);
        Assert.Contains("106", hojas["Turnos y cortes"]);
        Assert.Contains("Luis", hojas["Usuarios"]);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Solo_el_dueno_exporta(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, _) = await api.NegocioConCaja();
        var luis = await api.SesionDeCajero(negocio, "Luis", "4821");

        Assert.Equal(HttpStatusCode.Forbidden, (await luis.GetAsync($"/negocios/{negocio.NegocioId}/exportar")).StatusCode);
    }
}
