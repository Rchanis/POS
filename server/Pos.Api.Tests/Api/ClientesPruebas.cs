using System.Net;
using System.Net.Http.Json;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Api;

/// <summary>Ticket 24: Clientes con nombre y teléfono, el aviso de teléfono repetido y el receptor de la Venta.</summary>
public class ClientesPruebas
{
    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Registrar_un_cliente_pide_nombre_y_telefono_y_baja_a_la_caja(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";

        var sinTelefono = await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa" });
        var creado = await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "5555-1234", nitCui = "1234567-k" });

        Assert.Equal(HttpStatusCode.BadRequest, sinTelefono.StatusCode);
        Assert.Equal(HttpStatusCode.Created, creado.StatusCode);
        var bajada = await caja.GetFromJsonAsync<BajadaConClientes>($"{n}/caja/bajada?marca=0");
        var rosa = Assert.Single(bajada!.Clientes);
        Assert.Equal(("Doña Rosa", "55551234", "1234567-K"), (rosa.Nombre, rosa.Telefono, rosa.NitCui));
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task Un_telefono_repetido_pregunta_si_es_el_mismo(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, _) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Doña Rosa", telefono = "5555 1234" });

        var repetido = await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Rosa López", telefono = "55551234" });
        var aunAsi = await dueno.PostAsJsonAsync($"{n}/clientes", new { nombre = "Rosa López", telefono = "55551234", crearAunqueSeRepita = true });

        Assert.Equal(HttpStatusCode.Conflict, repetido.StatusCode);
        var cuerpo = await repetido.Content.ReadFromJsonAsync<TelefonoRepetido>();
        Assert.Equal(("telefono_repetido", "Doña Rosa"), (cuerpo!.Codigo, cuerpo.Cliente.Nombre));
        Assert.Equal(HttpStatusCode.Created, aunAsi.StatusCode);
    }

    [Theory, MemberData(nameof(Bases.Todas), MemberType = typeof(Bases))]
    public async Task La_venta_guarda_su_receptor_y_el_cliente(string @base)
    {
        await using var api = new ApiDePrueba(@base);
        var (negocio, dueno, caja) = await api.NegocioConCaja();
        var n = $"/negocios/{negocio.NegocioId}";
        var turno = Guid.NewGuid();
        var clienteId = Guid.NewGuid();

        await caja.Subir(negocio, Operaciones.AperturaTurno(turno, 0m),
            Operaciones.Venta(Guid.NewGuid(), "C1-0001", turno, 3000m, receptor: new { tipo = "NIT", documento = "1234567-K", nombre = "Ferretería X" },
                clienteId: clienteId));

        var venta = await dueno.GetFromJsonAsync<VentaConReceptor>($"{n}/ventas/numero/C1-0001");
        Assert.Equal(("NIT", "1234567-K", "Ferretería X"), (venta!.Receptor.Tipo, venta.Receptor.Documento, venta.Receptor.Nombre));
        Assert.Equal(clienteId, venta.ClienteId);
    }
}

public sealed record ClienteRespuesta(Guid Id, string Nombre, string Telefono, string? NitCui, string? Nota, bool PuedeFiar);

public sealed record BajadaConClientes(List<ClienteRespuesta> Clientes);

public sealed record TelefonoRepetido(string Codigo, string Mensaje, ClienteRespuesta Cliente);

public sealed record ReceptorRespuesta(string Tipo, string? Documento, string? Nombre);

public sealed record VentaConReceptor(ReceptorRespuesta Receptor, Guid? ClienteId);
