using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Pos.Repositorio;

namespace Pos.Pruebas.Api;

/// <summary>La API completa, llamada por HTTP como lo hace la app.</summary>
public sealed class Servidor(IAlmacen almacen, Action<IServiceCollection>? servicios = null) : IDisposable
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter(JsonNamingPolicy.CamelCase) },
    };

    private readonly WebApplicationFactory<Program> _fabrica = new WebApplicationFactory<Program>()
        .WithWebHostBuilder(web => web
            .UseEnvironment("Development")
            .UseSetting("ConnectionStrings:Pos", almacen.Conexion)
            .ConfigureTestServices(s => servicios?.Invoke(s)));

    /// <summary>El de la API, para sembrar lo que todavía no tiene ruta.</summary>
    public IRepositorio Repositorio => _fabrica.Services.GetRequiredService<IRepositorio>();

    public HttpClient SinUsuario() => _fabrica.CreateClient();

    /// <summary>Un Negocio nuevo con su Dueño y su Cajero, cada uno con su cliente HTTP.</summary>
    public async Task<(Guid Id, HttpClient Dueno, HttpClient Cajero)> NuevoNegocio()
    {
        var id = Guid.NewGuid();
        var dueno = new Usuario(id, Guid.NewGuid(), "Ana", Rol.Dueno);
        var cajero = new Usuario(id, Guid.NewGuid(), "Luis", Rol.Cajero);
        await Repositorio.CrearNegocio(new Negocio(id, "Tienda de prueba"), [dueno, cajero]);
        return (id, Como(dueno), Como(cajero));
    }

    public static async Task<T> Leer<T>(HttpResponseMessage respuesta)
    {
        Assert.True(respuesta.IsSuccessStatusCode, $"{respuesta.StatusCode}: {await respuesta.Content.ReadAsStringAsync()}");
        return (await respuesta.Content.ReadFromJsonAsync<T>(Json))!;
    }

    public static async Task<string> Codigo(HttpResponseMessage respuesta) =>
        (await respuesta.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("codigo").GetString()!;

    public void Dispose() => _fabrica.Dispose();

    private HttpClient Como(Usuario usuario)
    {
        var cliente = _fabrica.CreateClient();
        cliente.DefaultRequestHeaders.Add("X-Usuario", usuario.Id.ToString());
        cliente.BaseAddress = new Uri(cliente.BaseAddress!, $"/negocios/{usuario.NegocioId}/");
        return cliente;
    }
}
