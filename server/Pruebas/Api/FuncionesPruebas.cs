using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;

namespace Pos.Pruebas.Api;

public abstract class FuncionesPruebas(IAlmacen almacen) : IDisposable
{
    private readonly Servidor _servidor = new(almacen, s => s.AddSingleton<IMotivoParaNoApagar, EncargosAbiertos>());

    private record Configuracion(string Negocio, string[] Funciones);
    private record Estado(string Funcion, bool Encendida, MotivoLeido? Motivo);
    private record MotivoLeido(string Codigo, int Cantidad);

    [Fact]
    public async Task Un_Negocio_nuevo_empieza_con_las_tres_apagadas()
    {
        var (_, dueno, _) = await _servidor.NuevoNegocio();

        var estados = await Servidor.Leer<Estado[]>(await dueno.GetAsync("funciones"));

        Assert.Equal(
            [new("encargos", false, null), new("compras", false, null), new("codigosDelProveedor", false, null)], estados);
    }

    [Fact]
    public async Task Lo_que_enciende_el_Dueno_baja_con_la_configuracion_a_todos()
    {
        var (_, dueno, cajero) = await _servidor.NuevoNegocio();

        await Cambiar(dueno, "encargos", true);

        foreach (var usuario in new[] { dueno, cajero })
        {
            var configuracion = await Servidor.Leer<Configuracion>(await usuario.GetAsync("configuracion"));
            Assert.Equal("Tienda de prueba", configuracion.Negocio);
            Assert.Equal(["encargos"], configuracion.Funciones);
        }
    }

    [Fact]
    public async Task El_Cajero_no_ve_ni_cambia_las_Funciones()
    {
        var (_, dueno, cajero) = await _servidor.NuevoNegocio();

        var ver = await cajero.GetAsync("funciones");
        var cambiar = await Poner(cajero, "encargos", true);

        Assert.Equal(HttpStatusCode.Forbidden, ver.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, cambiar.StatusCode);
        Assert.Equal("solo_dueno", await Servidor.Codigo(cambiar));
        Assert.Empty(await Encendidas(dueno));
    }

    [Fact]
    public async Task Codigos_del_proveedor_pide_Compras_encendida()
    {
        var (_, dueno, _) = await _servidor.NuevoNegocio();

        var sinCompras = await Poner(dueno, "codigosDelProveedor", true);

        Assert.Equal(HttpStatusCode.Conflict, sinCompras.StatusCode);
        Assert.Equal("necesita_compras", await Servidor.Codigo(sinCompras));
        await Cambiar(dueno, "compras", true);
        await Cambiar(dueno, "codigosDelProveedor", true);
        Assert.Equal(["compras", "codigosDelProveedor"], await Encendidas(dueno));
    }

    [Fact]
    public async Task Apagar_Compras_esconde_los_Codigos_y_al_encenderla_vuelven()
    {
        var (_, dueno, _) = await _servidor.NuevoNegocio();
        await Cambiar(dueno, "compras", true);
        await Cambiar(dueno, "codigosDelProveedor", true);

        await Cambiar(dueno, "compras", false);
        Assert.Empty(await Encendidas(dueno));

        await Cambiar(dueno, "compras", true);
        Assert.Equal(["compras", "codigosDelProveedor"], await Encendidas(dueno));
    }

    [Fact]
    public async Task Una_Funcion_con_motivo_no_se_apaga_y_dice_por_que()
    {
        var (id, dueno, _) = await _servidor.NuevoNegocio();
        await Cambiar(dueno, "encargos", true);
        EncargosAbiertos.Por[id] = 3;

        var apagar = await Poner(dueno, "encargos", false);

        Assert.Equal(HttpStatusCode.Conflict, apagar.StatusCode);
        Assert.Equal("no_se_puede_apagar", await Servidor.Codigo(apagar));
        var estados = await Servidor.Leer<Estado[]>(await dueno.GetAsync("funciones"));
        Assert.Equal(new Estado("encargos", true, new MotivoLeido("encargos_abiertos", 3)), estados[0]);

        EncargosAbiertos.Por[id] = 0;
        await Cambiar(dueno, "encargos", false);
        Assert.Empty(await Encendidas(dueno));
    }

    [Fact]
    public async Task Rechaza_una_Funcion_que_no_existe()
    {
        var (_, dueno, _) = await _servidor.NuevoNegocio();

        Assert.Equal(HttpStatusCode.BadRequest, (await Poner(dueno, "reservas", true)).StatusCode);
    }

    [Fact]
    public async Task Nadie_entra_sin_Usuario_ni_a_otro_Negocio()
    {
        var (id, dueno, _) = await _servidor.NuevoNegocio();
        var (otro, _, _) = await _servidor.NuevoNegocio();

        Assert.Equal(HttpStatusCode.Unauthorized,
            (await _servidor.SinUsuario().GetAsync($"/negocios/{id}/configuracion")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await dueno.GetAsync($"/negocios/{otro}/configuracion")).StatusCode);
    }

    public void Dispose() => _servidor.Dispose();

    private static Task<HttpResponseMessage> Poner(HttpClient usuario, string funcion, bool encendida) =>
        usuario.PutAsJsonAsync("funciones", new { funcion, encendida });

    private static async Task Cambiar(HttpClient usuario, string funcion, bool encendida)
    {
        var estados = await Servidor.Leer<Estado[]>(await Poner(usuario, funcion, encendida));
        Assert.Equal(encendida, estados.Single(e => e.Funcion == funcion).Encendida);
    }

    private static async Task<string[]> Encendidas(HttpClient usuario) =>
        (await Servidor.Leer<Configuracion>(await usuario.GetAsync("configuracion"))).Funciones;

    /// <summary>Motivo inventado; el de verdad lo da el ticket 02.</summary>
    private class EncargosAbiertos : IMotivoParaNoApagar
    {
        public static readonly System.Collections.Concurrent.ConcurrentDictionary<Guid, int> Por = new();
        public Funcion Funcion => Funcion.Encargos;
        public Task<Motivo?> Buscar(Guid negocioId) => Task.FromResult(
            Por.GetValueOrDefault(negocioId) is > 0 and var n ? new Motivo("encargos_abiertos", n) : null);
    }
}

public class FuncionesEnMemoria(EnMemoria almacen) : FuncionesPruebas(almacen), IClassFixture<EnMemoria>;

public class FuncionesEnPostgres(EnPostgres almacen) : FuncionesPruebas(almacen), IClassFixture<EnPostgres>;
