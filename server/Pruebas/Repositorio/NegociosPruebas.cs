using Pos.Repositorio;

namespace Pos.Pruebas.Repositorio;

/// <summary>Batería compartida (ADR 0002): las mismas pruebas corren contra cada versión de la capa.</summary>
public abstract class NegociosPruebas(IAlmacen almacen)
{
    private readonly IRepositorio _repositorio = almacen.Repositorio;

    [Fact]
    public async Task Guarda_un_Negocio_con_sus_Usuarios()
    {
        var (negocio, dueno, cajero) = await CrearNegocio();

        Assert.Equal(negocio, await _repositorio.Negocio(negocio.Id));
        Assert.Equal(dueno, await _repositorio.Usuario(negocio.Id, dueno.Id));
        Assert.Equal(cajero, await _repositorio.Usuario(negocio.Id, cajero.Id));
        Assert.Equal([dueno, cajero], (await _repositorio.Usuarios()).Where(u => u.NegocioId == negocio.Id));
    }

    [Fact]
    public async Task No_encuentra_a_un_Usuario_desde_otro_Negocio()
    {
        var (_, dueno, _) = await CrearNegocio();
        var (otro, _, _) = await CrearNegocio();

        Assert.Null(await _repositorio.Usuario(otro.Id, dueno.Id));
    }

    [Fact]
    public async Task Crear_dos_veces_el_mismo_Negocio_deja_el_primero()
    {
        var (negocio, dueno, _) = await CrearNegocio();

        await _repositorio.CrearNegocio(negocio with { Nombre = "Otro nombre" }, [dueno]);

        Assert.Equal(negocio, await _repositorio.Negocio(negocio.Id));
    }

    [Fact]
    public async Task Un_Negocio_nuevo_no_tiene_Funciones_encendidas()
    {
        var (negocio, _, _) = await CrearNegocio();

        Assert.Empty(await _repositorio.Funciones(negocio.Id));
    }

    [Fact]
    public async Task Enciende_y_apaga_una_Funcion_sin_tocar_las_demas_ni_otros_Negocios()
    {
        var (negocio, _, _) = await CrearNegocio();
        var (otro, _, _) = await CrearNegocio();

        await _repositorio.GuardarFuncion(negocio.Id, Funcion.Encargos, true);
        await _repositorio.GuardarFuncion(negocio.Id, Funcion.Encargos, true);
        await _repositorio.GuardarFuncion(negocio.Id, Funcion.CodigosDelProveedor, true);
        await _repositorio.GuardarFuncion(negocio.Id, Funcion.Encargos, false);

        Assert.Equal([Funcion.CodigosDelProveedor], await _repositorio.Funciones(negocio.Id));
        Assert.Empty(await _repositorio.Funciones(otro.Id));
    }

    private async Task<(Negocio, Usuario Dueno, Usuario Cajero)> CrearNegocio()
    {
        var negocio = new Negocio(Guid.NewGuid(), "Tienda Ñandú");
        var dueno = new Usuario(negocio.Id, Guid.NewGuid(), "Ana", Rol.Dueno);
        var cajero = new Usuario(negocio.Id, Guid.NewGuid(), "Luis", Rol.Cajero);
        await _repositorio.CrearNegocio(negocio, [cajero, dueno]);
        return (negocio, dueno, cajero);
    }
}

public class NegociosEnMemoria(EnMemoria almacen) : NegociosPruebas(almacen), IClassFixture<EnMemoria>;

public class NegociosEnPostgres(EnPostgres almacen) : NegociosPruebas(almacen), IClassFixture<EnPostgres>;
