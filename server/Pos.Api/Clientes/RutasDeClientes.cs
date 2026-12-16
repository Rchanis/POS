using Pos.Api.Dominio;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Clientes;

/// <summary>
/// Datos de un Cliente. Con <c>CrearAunqueSeRepita</c> se crea aunque otro Cliente tenga ese teléfono
/// (después de preguntar "¿Es el mismo?" y contestar que no).
/// </summary>
public sealed record PedidoPuedeFiar(bool? PuedeFiar);

public sealed record PedidoLimite(decimal? Limite);

public sealed record PedidoCliente(string? Nombre, string? Telefono, string? NitCui, string? Nota, bool CrearAunqueSeRepita = false);

/// <summary>Clientes: los registra el Cajero o el Dueño, con conexión, y bajan a la Caja.</summary>
public static class RutasDeClientes
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var clientes = rutas.GrupoDelNegocio().MapGroup("/clientes");

        clientes.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Clientes.Todos(negocioId)).OrderBy(c => c.Nombre)));

        clientes.MapPost("", async (Guid negocioId, PedidoCliente pedido, IRepositorios repos) =>
        {
            if (Validar(pedido) is { } error) return error;
            var telefono = SoloDigitos(pedido.Telefono!);
            var repetido = (await repos.Clientes.Todos(negocioId)).FirstOrDefault(c => c.Activo && c.Telefono == telefono);
            if (repetido is not null && !pedido.CrearAunqueSeRepita)
                return Results.Json(
                    new { codigo = "telefono_repetido", mensaje = "Ya existe un Cliente con este teléfono. ¿Es el mismo?", cliente = repetido },
                    statusCode: StatusCodes.Status409Conflict);
            var cliente = new Cliente
            {
                Id = Guid.NewGuid(), Nombre = pedido.Nombre!.Trim(), Telefono = telefono,
                NitCui = Limpio(pedido.NitCui)?.ToUpperInvariant(), Nota = Limpio(pedido.Nota),
            };
            await repos.Clientes.Guardar(negocioId, cliente);
            return Results.Created($"/negocios/{negocioId}/clientes/{cliente.Id}", cliente);
        });

        // Solo el Dueño decide a quién se le fía.
        clientes.MapPut("/{clienteId:guid}/puede-fiar", async (Guid negocioId, Guid clienteId, PedidoPuedeFiar pedido, IRepositorios repos) =>
        {
            if (pedido.PuedeFiar is not { } puede) return Errores.FaltanCampos(["puedeFiar"]);
            if (await repos.Clientes.Obtener(negocioId, clienteId) is not { } cliente) return Errores.NoEncontrado("el Cliente");
            await repos.Clientes.Guardar(negocioId, cliente with { PuedeFiar = puede });
            return Results.NoContent();
        }).SoloDueno();

        // Límite de Fiado opcional (null lo quita). Solo el Dueño.
        clientes.MapPut("/{clienteId:guid}/limite", async (Guid negocioId, Guid clienteId, PedidoLimite pedido, IRepositorios repos) =>
        {
            if (pedido.Limite is < 0) return Errores.Invalido("limite_invalido", "El Límite no puede ser negativo.");
            if (await repos.Clientes.Obtener(negocioId, clienteId) is not { } cliente) return Errores.NoEncontrado("el Cliente");
            await repos.Clientes.Guardar(negocioId, cliente with { LimiteFiado = pedido.Limite });
            return Results.NoContent();
        }).SoloDueno();

        // Avisos que dejó la sincronización, del más nuevo al más viejo.
        rutas.GrupoDelNegocio().MapGet("/avisos", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Avisos.Todos(negocioId)).Reverse().Take(200))).SoloDueno();

        clientes.MapPut("/{clienteId:guid}", async (Guid negocioId, Guid clienteId, PedidoCliente pedido, IRepositorios repos) =>
        {
            if (Validar(pedido) is { } error) return error;
            if (await repos.Clientes.Obtener(negocioId, clienteId) is not { } cliente) return Errores.NoEncontrado("el Cliente");
            cliente = cliente with
            {
                Nombre = pedido.Nombre!.Trim(), Telefono = SoloDigitos(pedido.Telefono!),
                NitCui = Limpio(pedido.NitCui)?.ToUpperInvariant(), Nota = Limpio(pedido.Nota),
            };
            await repos.Clientes.Guardar(negocioId, cliente);
            return Results.Ok(cliente);
        });
    }

    private static IResult? Validar(PedidoCliente pedido) =>
        string.IsNullOrWhiteSpace(pedido.Nombre) || string.IsNullOrWhiteSpace(pedido.Telefono) || SoloDigitos(pedido.Telefono).Length < 8
            ? Errores.FaltanCampos(["nombre", "telefono"])
            : null;

    private static string SoloDigitos(string texto) => new(texto.Where(char.IsAsciiDigit).ToArray());

    private static string? Limpio(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();
}
