using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 20: lo del Cajero y lo del Dueño, y desactivar o reiniciar el PIN de un Cajero.</summary>
public class PermisosDelCajeroPruebas
{
    private sealed record Escenario(ApiDePrueba Api, NegocioConCaja Negocio, HttpClient Dueno, HttpClient Caja, Guid LuisId, HttpClient Luis);

    private static async Task<Escenario> ConCajero(string @base)
    {
        var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var luis = await (await dueno.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/usuarios", new { nombre = "Luis", pin = "4821" }))
            .Content.ReadFromJsonAsync<UsuarioListado>();
        var entrada = await (await caja.PostAsJsonAsync($"/negocios/{negocio.NegocioId}/caja/entrar", new { usuarioId = luis!.Id, pin = "4821" }))
            .Content.ReadFromJsonAsync<EntradaEnCaja>();
        var cliente = api.CreateClient();
        cliente.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", entrada!.Token);
        return new Escenario(api, negocio, dueno, caja, luis.Id, cliente);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Entrar_en_la_caja_da_una_sesion_del_usuario_con_su_rol(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;

        var negocio = await e.Luis.GetAsync($"/negocios/{e.Negocio.NegocioId}");

        Assert.Equal(HttpStatusCode.OK, negocio.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_api_rechaza_al_cajero_lo_que_es_solo_del_dueno(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;
        var n = $"/negocios/{e.Negocio.NegocioId}";

        var respuestas = new[]
        {
            await e.Luis.PostAsJsonAsync($"{n}/productos", new { nombre = "Pan", unidadBase = "pza", precio = 1m }),
            await e.Luis.GetAsync($"{n}/ventas"),
            await e.Luis.GetAsync($"{n}/turnos"),
            await e.Luis.GetAsync($"{n}/usuarios"),
            await e.Luis.PostAsJsonAsync($"{n}/usuarios", new { nombre = "Ana", pin = "7777" }),
            await e.Luis.PostAsJsonAsync($"{n}/dispositivos", new { tipo = "Caja" }),
            await e.Luis.PutAsJsonAsync($"{n}/metodos-pago", Array.Empty<object>()),
            await e.Luis.PutAsJsonAsync($"{n}/usuarios/{e.LuisId}/activo", new { activo = true }),
        };

        Assert.All(respuestas, r => Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_cajero_no_ve_el_costo_en_productos_ni_ventas(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;
        var n = $"/negocios/{e.Negocio.NegocioId}";
        var pan = await e.Api.CrearProducto(e.Dueno, e.Negocio.Sembrado, "Pan", "pza", 1.5m);
        await e.Dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = pan.Id, unidad = "pza", cantidad = 10m, costo = 1m } } });
        var turno = Guid.NewGuid();
        await e.Caja.Subir(e.Negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 1.5m, productoId: pan.Id));

        var productos = await e.Luis.GetFromJsonAsync<List<ProductoConExistencias>>($"{n}/productos");
        var venta = await e.Luis.GetFromJsonAsync<VentaConCosto>($"{n}/ventas/numero/C1-0001");
        var ventaDelDueno = await e.Dueno.GetFromJsonAsync<VentaConCosto>($"{n}/ventas/numero/C1-0001");

        Assert.Null(productos!.Single().Costo);
        Assert.Equal(9m, productos!.Single().Existencias);
        Assert.Null(venta!.Lineas!.Single().Costo);
        Assert.Equal(1m, ventaDelDueno!.Lineas!.Single().Costo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Desactivar_a_un_cajero_no_lo_borra_y_cierra_sus_sesiones(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;
        var n = $"/negocios/{e.Negocio.NegocioId}";

        var respuesta = await e.Dueno.PutAsJsonAsync($"{n}/usuarios/{e.LuisId}/activo", new { activo = false });

        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        var usuarios = await e.Dueno.GetFromJsonAsync<List<UsuarioListado>>($"{n}/usuarios");
        Assert.Contains(usuarios!, u => u is { Nombre: "Luis", Activo: false });
        Assert.Equal(HttpStatusCode.Unauthorized, (await e.Luis.GetAsync(n)).StatusCode);
        var bajada = await e.Caja.GetFromJsonAsync<BajadaConUsuarios>($"{n}/caja/bajada?marca=0");
        Assert.DoesNotContain(bajada!.Usuarios, u => u.Nombre == "Luis");
        var entrar = await e.Caja.PostAsJsonAsync($"{n}/caja/entrar", new { usuarioId = e.LuisId, pin = "4821" });
        Assert.Equal(HttpStatusCode.Unauthorized, entrar.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Lo_que_vendio_sin_conexion_antes_de_enterarse_queda_a_su_nombre(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;
        var n = $"/negocios/{e.Negocio.NegocioId}";
        await e.Dueno.PutAsJsonAsync($"{n}/usuarios/{e.LuisId}/activo", new { activo = false });
        var turno = Guid.NewGuid();

        var subida = await e.Caja.Subir(e.Negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 7.5m, usuarioId: e.LuisId));

        Assert.Empty(subida.Rechazadas);
        var venta = await e.Dueno.GetFromJsonAsync<VentaDeUsuario>($"{n}/ventas/numero/C1-0001");
        Assert.Equal(e.LuisId, venta!.UsuarioId);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_reinicia_el_pin_de_un_cajero(string @base)
    {
        var e = await ConCajero(@base);
        await using var _ = e.Api;
        var n = $"/negocios/{e.Negocio.NegocioId}";

        var respuesta = await e.Dueno.PutAsJsonAsync($"{n}/usuarios/{e.LuisId}/pin", new { pin = "3030" });

        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await e.Caja.PostAsJsonAsync($"{n}/caja/entrar", new { usuarioId = e.LuisId, pin = "4821" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK,
            (await e.Caja.PostAsJsonAsync($"{n}/caja/entrar", new { usuarioId = e.LuisId, pin = "3030" })).StatusCode);
    }
}

public sealed record EntradaEnCaja(Guid Id, string Nombre, string Rol, string Token);

public sealed record VentaDeUsuario(Guid Id, Guid UsuarioId);
