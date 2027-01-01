using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;

namespace Pos.Pruebas.Api;

/// <summary>
/// Lo nuevo de una Función apagada se rechaza, pero lo que sube tarde de la cola se acepta.
/// Usa una ruta y una operación inventadas; los tickets 02 en adelante ponen las de verdad.
/// </summary>
public abstract class ColaPruebas(IAlmacen almacen) : IDisposable
{
    private readonly ConcurrentDictionary<Guid, string> _anotados = new();
    private Servidor? _servidor;
    private Servidor ElServidor => _servidor ??= new(almacen, s => s
        .AddSingleton<IOperacionDeCola>(new Anotar(_anotados))
        .AddSingleton<IStartupFilter, RutaDeEncargos>());

    private record Respuesta(Guid Id, string? Rechazo);

    [Fact]
    public async Task Rechaza_lo_nuevo_de_una_Funcion_apagada()
    {
        var (_, dueno, cajero) = await ElServidor.NuevoNegocio();

        var apagada = await cajero.PostAsync("prueba-encargos", null);
        await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true });
        var encendida = await cajero.PostAsync("prueba-encargos", null);

        Assert.Equal(HttpStatusCode.Conflict, apagada.StatusCode);
        Assert.Equal("funcion_apagada", await Servidor.Codigo(apagada));
        Assert.Equal("""{"precio":"1234.50"}""", await encendida.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Acepta_lo_que_sube_tarde_de_la_cola_aunque_la_Funcion_este_apagada()
    {
        var (_, dueno, cajero) = await ElServidor.NuevoNegocio();
        await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = true });
        await dueno.PutAsJsonAsync("funciones", new { funcion = "encargos", encendida = false });
        var id = Guid.NewGuid();

        var respuestas = await Subir(cajero, new { id, tipo = "prueba", datos = new { texto = "Silla", precio = "1234.50" } });

        Assert.Equal([new(id, null)], respuestas);
        Assert.Equal("Silla de Luis a 1234.50", _anotados[id]);
    }

    [Fact]
    public async Task Una_operacion_rechazada_no_detiene_a_las_que_siguen()
    {
        var (_, _, cajero) = await ElServidor.NuevoNegocio();
        var ids = Enumerable.Range(0, 4).Select(_ => Guid.NewGuid()).ToArray();

        var respuestas = await Subir(cajero,
            new { id = ids[0], tipo = "no_existe", datos = new { } },
            new { id = ids[1], tipo = "prueba", datos = new { texto = "Silla" } },
            new { id = ids[2], tipo = "prueba", datos = new { texto = "", precio = "1" } },
            new { id = ids[3], tipo = "prueba", datos = new { texto = "Mesa", precio = "1" } });

        Assert.Equal(
            [new(ids[0], "operacion_desconocida"), new(ids[1], "datos_invalidos"), new(ids[2], "falta_texto"), new(ids[3], null)],
            respuestas);
        Assert.Equal([ids[3]], _anotados.Keys);
    }

    public void Dispose() => _servidor?.Dispose();

    private static async Task<Respuesta[]> Subir(HttpClient usuario, params object[] operaciones) =>
        await Servidor.Leer<Respuesta[]>(await usuario.PostAsJsonAsync("cola", operaciones));

    private class Anotar(ConcurrentDictionary<Guid, string> anotados) : IOperacionDeCola
    {
        private record Datos(string Texto, decimal Precio);

        public string Tipo => "prueba";

        public Task Aplicar(Sesion sesion, Guid id, JsonElement datos)
        {
            var (texto, precio) = datos.Deserialize<Datos>(FormatoJson.Opciones)!;
            if (texto == "") throw new Rechazo("falta_texto");
            anotados.TryAdd(id, $"{texto} de {sesion.Usuario.Nombre} a {precio}");
            return Task.CompletedTask;
        }
    }

    private class RutaDeEncargos : IStartupFilter
    {
        public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> siguiente) => app =>
        {
            app.UseRouting();
            app.UseEndpoints(rutas => rutas.MapNegocio().MapPost("/prueba-encargos", () => new { Precio = 1234.50m })
                .Requiere(Funcion.Encargos));
            siguiente(app);
        };
    }
}

public class ColaEnMemoria(EnMemoria almacen) : ColaPruebas(almacen), IClassFixture<EnMemoria>;

public class ColaEnPostgres(EnPostgres almacen) : ColaPruebas(almacen), IClassFixture<EnPostgres>;
