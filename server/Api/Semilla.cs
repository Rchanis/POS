using Pos.Repositorio;

namespace Pos;

/// <summary>Datos inventados para desarrollo.</summary>
public static class Semilla
{
    public static Task Sembrar(IRepositorio repositorio)
    {
        var negocio = new Negocio(new Guid("11111111-1111-4111-8111-111111111111"), "Mi Tienda");
        return repositorio.CrearNegocio(negocio,
        [
            new(negocio.Id, new Guid("22222222-2222-4222-8222-222222222222"), "Ana", Rol.Dueno),
            new(negocio.Id, new Guid("33333333-3333-4333-8333-333333333333"), "Luis", Rol.Cajero),
        ]);
    }
}
