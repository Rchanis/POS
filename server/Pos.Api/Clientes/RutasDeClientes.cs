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

/// <summary>Una fila de la pantalla Fiados.</summary>
public sealed record FiadoVista(Guid Id, string Nombre, string Telefono, decimal Saldo, decimal? LimiteFiado, int? DiasDesdeUltimoAbono, bool SobreLimite);

public sealed record PedidoCliente(string? Nombre, string? Telefono, string? NitCui, string? Nota, bool CrearAunqueSeRepita = false);

/// <summary>Clientes: los registra el Cajero o el Dueño, con conexión, y bajan a la Caja.</summary>
public static class RutasDeClientes
{
    public static void Mapear(IEndpointRouteBuilder rutas)
    {
        var clientes = rutas.GrupoDelNegocio().MapGroup("/clientes");

        clientes.MapGet("", async (Guid negocioId, IRepositorios repos) =>
            Results.Ok((await repos.Clientes.Todos(negocioId)).Where(c => c.Activo).OrderBy(c => c.Nombre)));

        // Estado de cuenta: Fiados, Abonos, anulaciones y devoluciones en orden, con el Saldo después de cada uno.
        clientes.MapGet("/{clienteId:guid}/cuenta", async (Guid negocioId, Guid clienteId, IRepositorios repos) =>
        {
            if (await repos.Clientes.Obtener(negocioId, clienteId) is null) return Errores.NoEncontrado("el Cliente");
            return Results.Ok(await Cuenta(repos, negocioId, clienteId));
        }).SoloDueno();

        // No se borra un Cliente con Saldo: con Saldo cero se desactiva y conserva su historial.
        clientes.MapDelete("/{clienteId:guid}", async (Guid negocioId, Guid clienteId, IRepositorios repos) =>
        {
            if (await repos.Clientes.Obtener(negocioId, clienteId) is not { } cliente) return Errores.NoEncontrado("el Cliente");
            if (cliente.Saldo != 0)
                return Errores.Respuesta(StatusCodes.Status409Conflict, "saldo_pendiente", "No se puede quitar un Cliente con Saldo distinto de cero.");
            await repos.Clientes.Guardar(negocioId, cliente with { Activo = false });
            return Results.NoContent();
        }).SoloDueno();

        // Fiados: a quién cobrar, del Saldo más alto al más bajo.
        rutas.GrupoDelNegocio().MapGet("/fiados", async (Guid negocioId, IRepositorios repos, TimeProvider reloj) =>
        {
            var hoy = reloj.GetUtcNow();
            var ultimoAbono = (await repos.Cuentas.Todos(negocioId)).Where(m => m.Tipo == "abono")
                .GroupBy(m => m.ClienteId).ToDictionary(g => g.Key, g => g.Max(m => m.FechaHora));
            return Results.Ok((await repos.Clientes.Todos(negocioId))
                .Where(c => c.Activo && c.Saldo > 0)
                .OrderByDescending(c => c.Saldo)
                .Select(c => new FiadoVista(c.Id, c.Nombre, c.Telefono, c.Saldo, c.LimiteFiado,
                    ultimoAbono.TryGetValue(c.Id, out var fecha) ? (int)(hoy - fecha).TotalDays : null,
                    c.LimiteFiado is { } limite && c.Saldo > limite)));
        }).SoloDueno();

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

    private static async Task<List<MovimientoDeCuenta>> Cuenta(IRepositorios repos, Guid negocioId, Guid clienteId) =>
        (await repos.Cuentas.Todos(negocioId)).Where(m => m.ClienteId == clienteId).ToList();

    private static IResult? Validar(PedidoCliente pedido) =>
        string.IsNullOrWhiteSpace(pedido.Nombre) || string.IsNullOrWhiteSpace(pedido.Telefono) || SoloDigitos(pedido.Telefono).Length < 8
            ? Errores.FaltanCampos(["nombre", "telefono"])
            : null;

    private static string SoloDigitos(string texto) => new(texto.Where(char.IsAsciiDigit).ToArray());

    private static string? Limpio(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();
}
