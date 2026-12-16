using Pos.Api.Dominio;
using Pos.Api.Repositorios;
using Pos.Api.Tests.Apoyo;

namespace Pos.Api.Tests.Repositorios;

/// <summary>
/// La batería de la capa de repositorios (ADR 0002): las mismas pruebas corren contra cada versión.
/// </summary>
public abstract class BateriaRepositorios
{
    protected abstract IRepositorios Crear();

    [Fact]
    public async Task Guarda_y_lee_un_negocio()
    {
        var repos = Crear();
        var negocio = new Negocio(Guid.NewGuid(), "Carnicería La Vaca");

        await repos.Negocios.Crear(negocio);

        Assert.Equal(negocio, await repos.Negocios.Obtener(negocio.Id));
        Assert.Null(await repos.Negocios.Obtener(Guid.NewGuid()));
    }

    [Fact]
    public async Task Busca_un_usuario_por_correo_sin_importar_mayusculas()
    {
        var repos = Crear();
        var negocio = new Negocio(Guid.NewGuid(), "Tienda");
        await repos.Negocios.Crear(negocio);
        var usuario = new Usuario(Guid.NewGuid(), negocio.Id, "Ana", "ana@tienda.gt", "hash", Rol.Dueno);

        await repos.Usuarios.Crear(usuario);

        Assert.Equal(usuario, await repos.Usuarios.BuscarPorCorreo("ANA@tienda.gt"));
        Assert.Null(await repos.Usuarios.BuscarPorCorreo("otra@tienda.gt"));
    }

    [Fact]
    public async Task Guarda_y_lee_una_sesion()
    {
        var repos = Crear();
        var negocio = new Negocio(Guid.NewGuid(), "Tienda");
        await repos.Negocios.Crear(negocio);
        var usuario = new Usuario(Guid.NewGuid(), negocio.Id, "Ana", "ana@tienda.gt", "hash", Rol.Dueno);
        await repos.Usuarios.Crear(usuario);
        var sesion = new Sesion("tok", usuario.Id, negocio.Id, Rol.Dueno);

        await repos.Sesiones.Crear(sesion);

        Assert.Equal(sesion, await repos.Sesiones.Obtener("tok"));
        Assert.Null(await repos.Sesiones.Obtener("otro"));
    }
}

public class BateriaRepositoriosEnMemoria : BateriaRepositorios
{
    protected override IRepositorios Crear() => new RepositoriosEnMemoria();
}

public class BateriaRepositoriosPostgres : BateriaRepositorios
{
    protected override IRepositorios Crear() => RepositoriosPostgres.Abrir(Bases.NuevoEsquemaPostgres());
}
