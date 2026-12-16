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

        Assert.Equal(Json.Escribir(negocio), Json.Escribir(await repos.Negocios.Obtener(negocio.Id)));
        Assert.Null(await repos.Negocios.Obtener(Guid.NewGuid()));
    }

    [Fact]
    public async Task Actualiza_un_negocio_con_sus_datos_fiscales_y_configuracion()
    {
        var repos = Crear();
        var negocio = new Negocio(Guid.NewGuid(), "Tienda");
        await repos.Negocios.Crear(negocio);
        var cambiado = negocio with
        {
            Regimen = Regimen.PequenoContribuyente,
            DatosFiscales = new DatosFiscales("123", "Ana", "Tienda Ana", "1", "Zona 1", null, null),
            Configuracion = new Configuracion { MetodosPago = [new MetodoPago("Efectivo", true, false)] },
        };

        await repos.Negocios.Actualizar(cambiado);

        Assert.Equal(Json.Escribir(cambiado), Json.Escribir(await repos.Negocios.Obtener(negocio.Id)));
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
    public async Task Un_cajero_sin_correo_guarda_su_pin_y_se_desactiva()
    {
        var repos = Crear();
        var negocio = new Negocio(Guid.NewGuid(), "Tienda");
        var otro = new Negocio(Guid.NewGuid(), "Otra tienda");
        await repos.Negocios.Crear(negocio);
        await repos.Negocios.Crear(otro);
        var cajero = new Usuario(Guid.NewGuid(), negocio.Id, "Luis", null, null, Rol.Cajero) { HashPin = "pin" };
        await repos.Usuarios.Crear(cajero);
        await repos.Usuarios.Crear(new Usuario(Guid.NewGuid(), otro.Id, "Ana", null, null, Rol.Cajero));

        await repos.Usuarios.Actualizar(cajero with { HashPin = "otro", Activo = false });

        var guardado = Assert.Single(await repos.Usuarios.Todos(negocio.Id));
        Assert.Equal(cajero with { HashPin = "otro", Activo = false }, guardado);
        Assert.Equal(guardado, await repos.Usuarios.Obtener(cajero.Id));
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

    [Fact]
    public async Task Una_coleccion_guarda_lee_y_separa_por_negocio()
    {
        var repos = Crear();
        var (uno, otro) = (await NuevoNegocio(repos), await NuevoNegocio(repos));
        var tubo = Tubo();

        await repos.Productos.Guardar(uno, tubo);

        Assert.Equal(tubo.Nombre, (await repos.Productos.Obtener(uno, tubo.Id))!.Nombre);
        Assert.Null(await repos.Productos.Obtener(otro, tubo.Id));
        Assert.Single(await repos.Productos.Todos(uno));
        Assert.Empty(await repos.Productos.Todos(otro));
    }

    [Fact]
    public async Task Otro_negocio_no_puede_sobrescribir_un_documento_ajeno()
    {
        var repos = Crear();
        var (uno, otro) = (await NuevoNegocio(repos), await NuevoNegocio(repos));
        var tubo = Tubo();
        await repos.Productos.Guardar(uno, tubo);

        try { await repos.Productos.Guardar(otro, tubo with { Nombre = "Robado" }); } catch { /* rechazarlo también vale */ }

        Assert.Equal("Tubo PVC", (await repos.Productos.Obtener(uno, tubo.Id))!.Nombre);
        Assert.Null(await repos.Productos.Obtener(otro, tubo.Id));
    }

    [Fact]
    public async Task Los_cambios_desde_una_marca_traen_solo_lo_nuevo_en_orden()
    {
        var repos = Crear();
        var negocio = await NuevoNegocio(repos);
        var (tubo, clavo) = (Tubo(), Tubo() with { Id = Guid.NewGuid(), Nombre = "Clavo" });
        await repos.Productos.Guardar(negocio, tubo);
        await repos.Productos.Guardar(negocio, clavo);

        var todo = await repos.Productos.CambiosDesde(negocio, 0);
        Assert.Equal(["Tubo PVC", "Clavo"], todo.Documentos.Select(p => p.Nombre));

        await repos.Productos.Guardar(negocio, tubo with { Precio = 13m });
        var nuevo = await repos.Productos.CambiosDesde(negocio, todo.Marca);
        Assert.Equal(13m, Assert.Single(nuevo.Documentos).Precio);

        var nada = await repos.Productos.CambiosDesde(negocio, nuevo.Marca);
        Assert.Empty(nada.Documentos);
        Assert.Equal(nuevo.Marca, nada.Marca);
    }

    [Fact]
    public async Task Borrar_una_coleccion_de_un_negocio_no_toca_la_de_otro()
    {
        var repos = Crear();
        var (uno, otro) = (await NuevoNegocio(repos), await NuevoNegocio(repos));
        await repos.Productos.Guardar(uno, Tubo());
        await repos.Productos.Guardar(otro, Tubo());

        await repos.Productos.BorrarTodo(uno);

        Assert.Empty(await repos.Productos.Todos(uno));
        Assert.Single(await repos.Productos.Todos(otro));
    }

    private static async Task<Guid> NuevoNegocio(IRepositorios repos)
    {
        var negocio = new Negocio(Guid.NewGuid(), "Negocio");
        await repos.Negocios.Crear(negocio);
        return negocio.Id;
    }

    private static Producto Tubo() => new()
    {
        Id = Guid.NewGuid(), Nombre = "Tubo PVC", UnidadBase = Medidas.Predefinida("m")!, Precio = 12m,
    };
}

public class BateriaRepositoriosEnMemoria : BateriaRepositorios
{
    protected override IRepositorios Crear() => new RepositoriosEnMemoria();
}

public class BateriaRepositoriosPostgres : BateriaRepositorios
{
    protected override IRepositorios Crear() => RepositoriosPostgres.Abrir(Bases.NuevoEsquemaPostgres());
}
