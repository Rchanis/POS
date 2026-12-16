using Pos.Api.Dominio;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

/// <summary>Siembra a mano un Negocio con su Dueño titular, mientras no exista el panel interno (ticket 37).</summary>
public sealed class Siembra(IRepositorios repos)
{
    public async Task<(Guid NegocioId, Guid DuenoId)> SembrarNegocio(
        string nombre, string nombreDueno, string correo, string contrasena, Regimen regimen = Regimen.General)
    {
        var negocio = new Negocio(Guid.NewGuid(), nombre, regimen);
        await repos.Negocios.Crear(negocio);
        var dueno = new Usuario(Guid.NewGuid(), negocio.Id, nombreDueno, correo, Contrasenas.Hash(contrasena), Rol.Dueno) { Titular = true };
        await repos.Usuarios.Crear(dueno);
        return (negocio.Id, dueno.Id);
    }
}
