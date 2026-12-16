using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 09: el Dueño guarda los datos fiscales y bajan a la Caja.</summary>
public class DatosFiscalesPruebas
{
    private static object DatosDeEjemplo(string regimen = "PequenoContribuyente") => new
    {
        nit = "1234567-8",
        razonSocial = "Roberto Pérez",
        nombreComercial = "Ferretería El Clavo",
        establecimiento = "1",
        direccion = "3a calle 4-15 zona 1, Antigua Guatemala",
        regimen,
        fraseIsr = "Sujeto a pagos trimestrales ISR",
        logo = "iVBORw0KGgo=",
    };

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_dueno_guarda_los_datos_fiscales_y_bajan_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();

        var respuesta = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/datos-fiscales", DatosDeEjemplo());

        Assert.Equal(HttpStatusCode.OK, respuesta.StatusCode);
        var bajada = await caja.GetFromJsonAsync<BajadaConDatos>($"/negocios/{negocio.NegocioId}/caja/bajada?marca=0");
        Assert.Equal("PequenoContribuyente", bajada!.Negocio.Regimen);
        Assert.Equal("1234567-8", bajada.Negocio.DatosFiscales!.Nit);
        Assert.Equal("Ferretería El Clavo", bajada.Negocio.DatosFiscales.NombreComercial);
        Assert.Equal("iVBORw0KGgo=", bajada.Negocio.DatosFiscales.Logo);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Cambiar_el_regimen_no_cambia_las_ventas_que_ya_subieron(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var turno = Guid.NewGuid();
        var venta = Guid.NewGuid();
        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m), Operaciones.Venta(venta, "C1-0001", turno, 11.2m));

        await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/datos-fiscales", DatosDeEjemplo("PequenoContribuyente"));

        var guardada = await dueno.GetFromJsonAsync<VentaConRegimen>($"/negocios/{negocio.NegocioId}/ventas/{venta}");
        Assert.Equal("General", guardada!.Regimen);
        Assert.Equal(10m, guardada.Gravable);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task El_regimen_es_obligatorio_y_debe_existir(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();

        var respuesta = await dueno.PutAsJsonAsync($"/negocios/{negocio.NegocioId}/datos-fiscales", new { nit = "CF", regimen = "Inventado" });

        Assert.Equal(HttpStatusCode.BadRequest, respuesta.StatusCode);
    }
}

public sealed record DatosFiscalesRespuesta(string? Nit, string? RazonSocial, string? NombreComercial, string? Logo);

public sealed record NegocioConDatos(Guid Id, string Nombre, string Regimen, DatosFiscalesRespuesta? DatosFiscales);

public sealed record BajadaConDatos(long Marca, NegocioConDatos Negocio);

public sealed record VentaConRegimen(Guid Id, string Regimen, decimal? Gravable);
