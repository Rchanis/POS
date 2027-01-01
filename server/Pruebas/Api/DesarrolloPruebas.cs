using System.Net;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;

namespace Pos.Pruebas.Api;

public class DesarrolloPruebas
{
    private record UsuarioLeido(Guid NegocioId, Guid Id, string Nombre, string Rol);

    [Fact]
    public async Task Siembra_un_Negocio_con_un_Dueno_y_un_Cajero_para_elegir()
    {
        using var servidor = new Servidor(new EnMemoria());

        var usuarios = await Servidor.Leer<UsuarioLeido[]>(
            await servidor.SinUsuario().GetAsync("/desarrollo/usuarios"));

        Assert.Equal(["dueno", "cajero"], usuarios.Select(u => u.Rol));
        Assert.Single(usuarios.Select(u => u.NegocioId).Distinct());
    }

    [Theory]
    [InlineData("Production")]
    [InlineData("Staging")]
    public void No_arranca_fuera_de_desarrollo(string ambiente)
    {
        using var fabrica = new WebApplicationFactory<Program>().WithWebHostBuilder(web =>
            web.UseEnvironment(ambiente).UseSetting("ConnectionStrings:Pos", ""));

        var error = Assert.Throws<InvalidOperationException>(() => fabrica.CreateClient());

        Assert.Contains("desarrollo", error.Message);
    }

    [Fact]
    public void Escucha_solo_en_localhost_aunque_se_pida_otra_direccion()
    {
        using var fabrica = new WebApplicationFactory<Program>().WithWebHostBuilder(web => web
            .UseEnvironment("Development").UseSetting("ConnectionStrings:Pos", "")
            .UseSetting("Puerto", "0").UseUrls("http://0.0.0.0:0"));
        fabrica.UseKestrel();
        fabrica.StartServer();

        var direcciones = fabrica.Services.GetRequiredService<Microsoft.AspNetCore.Hosting.Server.IServer>()
            .Features.Get<IServerAddressesFeature>()!.Addresses;

        Assert.All(direcciones, d => Assert.True(IPAddress.IsLoopback(IPAddress.Parse(new Uri(d).Host.Trim('[', ']'))), d));
        Assert.NotEmpty(direcciones);
    }
}
