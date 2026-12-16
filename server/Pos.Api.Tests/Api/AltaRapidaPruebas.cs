using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 23: Alta rápida desde la Caja (sube por la cola) y la lista "Por completar".</summary>
public class AltaRapidaPruebas
{
    private static object AltaRapida(Guid productoId, string nombre, decimal precio, string unidad, string? codigo, Guid? autorizadoPor = null) => new
    {
        id = Guid.NewGuid(),
        tipo = "altaRapida",
        datos = new { productoId, nombre, precio, unidadBase = unidad, codigo, usuarioId = Guid.NewGuid(), autorizadoPor },
    };

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_alta_rapida_hecha_sin_conexion_sube_por_la_cola_y_crea_el_producto(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var id = Guid.NewGuid();
        var turno = Guid.NewGuid();

        var subida = await caja.Subir(negocio, AltaRapida(id, "Silicón transparente", 35m, "pza", "7501234567890"),
            Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 35m, productoId: id));

        Assert.Empty(subida.Rechazadas);
        var productos = await dueno.GetFromJsonAsync<List<ProductoDeAltaRapida>>($"/negocios/{negocio.NegocioId}/productos");
        var silicon = productos!.Single();
        Assert.Equal((id, "Silicón transparente", 35m, "7501234567890", true), (silicon.Id, silicon.Nombre, silicon.Precio, silicon.Codigo, silicon.AltaRapida));
        Assert.Equal(-1m, silicon.Existencias);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Una_unidad_desconocida_se_rechaza_con_su_motivo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, _, caja) = await api.NegocioConCaja();

        var subida = await caja.Subir(negocio, AltaRapida(Guid.NewGuid(), "Algo", 5m, "xyz", null));

        Assert.Contains("unidad", Assert.Single(subida.Rechazadas).Motivo, StringComparison.OrdinalIgnoreCase);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Por_completar_junta_los_de_alta_rapida_y_los_sin_costo_o_existencias(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var completo = await api.CrearProducto(dueno, negocio.Sembrado, "Martillo", "pza", 85m);
        await dueno.PostAsJsonAsync($"{n}/entradas", new { lineas = new[] { new { productoId = completo.Id, unidad = "pza", cantidad = 5m, costo = 60m } } });
        await api.CrearProducto(dueno, negocio.Sembrado, "Lija", "pza", 4m);
        await api.GuardarProductoCompleto(dueno, negocio, null, new { nombre = "Corte de llave", unidadBase = "pza", precio = 15m, llevaExistencias = false });
        var rapido = Guid.NewGuid();
        await caja.Subir(negocio, AltaRapida(rapido, "Silicón", 35m, "pza", null));

        var porCompletar = await dueno.GetFromJsonAsync<List<ProductoPorCompletar>>($"{n}/productos/por-completar");

        Assert.Equal(["Lija", "Silicón"], porCompletar!.Select(p => p.Nombre).Order());
        Assert.Contains(porCompletar!, p => p is { Nombre: "Silicón", AltaRapida: true });
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Al_completarlo_en_el_editor_deja_de_ser_alta_rapida(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var rapido = Guid.NewGuid();
        await caja.Subir(negocio, AltaRapida(rapido, "Silicón", 35m, "pza", null));

        await api.GuardarProductoCompleto(dueno, negocio, rapido, new { nombre = "Silicón transparente 280 ml" });

        var productos = await dueno.GetFromJsonAsync<List<ProductoDeAltaRapida>>($"/negocios/{negocio.NegocioId}/productos");
        Assert.False(productos!.Single().AltaRapida);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_ajuste_alta_rapida_al_vender_viene_apagado_y_baja_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var antes = await caja.GetFromJsonAsync<BajadaConAjustes>($"{n}/caja/bajada?marca=0");

        var respuesta = await dueno.PutAsJsonAsync($"{n}/ajustes", new { altaRapidaAlVender = true });

        Assert.False(antes!.Negocio.AltaRapidaAlVender);
        Assert.Equal(HttpStatusCode.NoContent, respuesta.StatusCode);
        var despues = await caja.GetFromJsonAsync<BajadaConAjustes>($"{n}/caja/bajada?marca=0");
        Assert.True(despues!.Negocio.AltaRapidaAlVender);
    }
}

public sealed record ProductoDeAltaRapida(Guid Id, string Nombre, decimal? Precio, string? Codigo, bool AltaRapida, decimal Existencias);

public sealed record ProductoPorCompletar(Guid Id, string Nombre, bool AltaRapida);

public sealed record NegocioConAjustes(bool AltaRapidaAlVender);

public sealed record BajadaConAjustes(NegocioConAjustes Negocio);
