using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

public record DatosDeCliente(string Nombre, string Telefono, bool AunqueSeRepita = false);

/// <summary>Lo que manda la app al anotar, igual por la ruta y por la cola. Los id nacen en el dispositivo.</summary>
public record DatosDeEncargo(
    Guid ClienteId, DateTimeOffset AnotadoEn, IReadOnlyList<DatosDeLinea> Lineas, string? Nota = null);

public record DatosDeLinea(
    Guid Id, string Descripcion, decimal Cantidad, decimal Precio, Guid? ProductoId = null,
    decimal? CostoEstimado = null, string? Enlace = null, Guid? FotoId = null,
    IReadOnlyList<CodigoEnProveedor>? Codigos = null);

/// <summary>Reglas para registrar Clientes y anotar Encargos.</summary>
public class Encargos(Sesion sesion, IRepositorio repositorio, CodigosDelProveedor codigos)
{
    private const decimal Maximo = 1_000_000_000m;
    private const int FotoMaxima = 5 * 1024 * 1024;

    /// <summary>Si el teléfono ya es de otro Cliente devuelve ese, para que la app pregunte si es el mismo.</summary>
    public Task<Cliente> Registrar(Guid id, DatosDeCliente datos)
    {
        var cliente = new Cliente(sesion.NegocioId, id, Texto(datos.Nombre, 200)!, Texto(datos.Telefono, 40)!);
        Exigir(cliente.TelefonoClave != "");
        return repositorio.CrearCliente(cliente, datos.AunqueSeRepita);
    }

    public async Task Anotar(Guid id, DatosDeEncargo datos, bool deLaCola)
    {
        Exigir(datos.Lineas.Count is > 0 and <= 100 && datos.Lineas.All(l => l is not null)
            && datos.Lineas.DistinctBy(l => l.Id).Count() == datos.Lineas.Count);
        if ((await repositorio.Clientes(sesion.NegocioId)).All(c => c.Id != datos.ClienteId))
            throw new Rechazo("cliente_desconocido");
        var productos = (await repositorio.Productos(sesion.NegocioId)).Select(p => p.Id).ToHashSet();

        var lineas = new List<LineaDeEncargo>();
        foreach (var l in datos.Lineas)
        {
            Exigir(l.Cantidad is > 0 and < Maximo && decimal.Round(l.Cantidad, 3) == l.Cantidad);
            ExigirPrecio(l.Precio);
            if (l.CostoEstimado is { } costo)
            {
                if (sesion.Usuario.Rol != Rol.Dueno) throw new Rechazo("solo_dueno", StatusCodes.Status403Forbidden);
                Exigir(costo is >= 0 and < Maximo && decimal.Round(costo, 2) == costo);
            }
            if (l.ProductoId is { } producto && !productos.Contains(producto)) throw new Rechazo("producto_desconocido");
            if (l.FotoId is { } foto && await repositorio.Foto(sesion.NegocioId, foto) is null)
                throw new Rechazo("foto_desconocida");
            var enlace = Texto(l.Enlace, 2000);
            if (enlace is not null && !(Uri.TryCreate(enlace, UriKind.Absolute, out var uri)
                    && (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps)))
                throw new Rechazo("enlace_invalido");
            lineas.Add(new(l.Id, l.ProductoId, Texto(l.Descripcion, 500)!, l.Cantidad, l.Precio, l.CostoEstimado, enlace,
                l.FotoId, EstadoDeLinea.Pendiente)
            {
                Codigos = await codigos.AlAnotar(l),
            });
        }

        // La hora es la del dispositivo, porque pudo anotarse sin conexión; un reloj adelantado no cuenta.
        var (ahora, anotado) = (DateTime.UtcNow, datos.AnotadoEn.UtcDateTime);
        var encargo = new Encargo(sesion.NegocioId, id, datos.ClienteId, Texto(datos.Nota, 1000), sesion.Usuario.Id,
            anotado < ahora ? anotado : ahora, lineas);
        if (!await repositorio.CrearEncargo(encargo, soloSiEstaEncendida: !deLaCola)) throw new Rechazo("funcion_apagada");
    }

    public async Task CambiarPrecio(Guid encargoId, Guid lineaId, decimal precio, decimal? antes)
    {
        ExigirPrecio(precio);
        var resultado = await repositorio.CambiarPrecio(
            sesion.NegocioId, encargoId, lineaId, precio, antes, sesion.Usuario.Id, DateTime.UtcNow);
        if (resultado == ResultadoDePrecio.LineaCerrada) throw new Rechazo("linea_cerrada");
        if (resultado == ResultadoDePrecio.YaCambio) throw new Rechazo("precio_ya_cambio");
    }

    public async Task MarcarLlego(Guid encargoId, Guid lineaId)
    {
        if (!await repositorio.MarcarLlego(sesion.NegocioId, encargoId, lineaId)) throw new Rechazo("linea_cerrada");
    }

    public Task CambiarPorcentaje(decimal porcentaje)
    {
        Exigir(porcentaje is >= 0 and <= 1000 && decimal.Round(porcentaje, 2) == porcentaje);
        return repositorio.GuardarPorcentajeSugerido(sesion.NegocioId, porcentaje);
    }

    public async Task GuardarFoto(Guid id, Stream cuerpo)
    {
        using var datos = new MemoryStream();
        var parte = new byte[81920];
        for (int leidos; (leidos = await cuerpo.ReadAsync(parte)) > 0;)
        {
            datos.Write(parte, 0, leidos);
            if (datos.Length > FotoMaxima) throw new Rechazo("foto_muy_grande", StatusCodes.Status413PayloadTooLarge);
        }
        var foto = datos.ToArray();
        await repositorio.GuardarFoto(new(sesion.NegocioId, id, TipoDeFoto(foto), foto));
    }

    /// <summary>Por sus primeros bytes: lo que diga quien la sube no cuenta.</summary>
    private static string TipoDeFoto(ReadOnlySpan<byte> foto)
    {
        if (foto.StartsWith((ReadOnlySpan<byte>)[0xFF, 0xD8, 0xFF])) return "image/jpeg";
        if (foto.StartsWith((ReadOnlySpan<byte>)[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return "image/png";
        if (foto.Length >= 12 && foto.StartsWith("RIFF"u8) && foto[8..12].SequenceEqual("WEBP"u8)) return "image/webp";
        throw new Rechazo("foto_invalida", StatusCodes.Status400BadRequest);
    }

    internal static void ExigirPrecio(decimal precio) =>
        Exigir(precio is > 0 and < Maximo && decimal.Round(precio, 2) == precio);

    /// <summary>Sin espacios de más; un texto vacío es inválido y uno que falta es nulo.</summary>
    internal static string? Texto(string? texto, int largo)
    {
        if (texto is null) return null;
        texto = texto.Trim();
        Exigir(texto.Length > 0 && texto.Length <= largo && !texto.Contains('\0')); // PostgreSQL no guarda \0
        return texto;
    }

    internal static void Exigir(bool cumple)
    {
        if (!cumple) throw new Rechazo("datos_invalidos", StatusCodes.Status400BadRequest);
    }
}

/// <summary>Un Encargo anotado sin conexión.</summary>
public class EncargoDeLaCola(Encargos encargos) : IOperacionDeCola
{
    public string Tipo => "encargo";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) =>
        encargos.Anotar(id, datos.Deserialize<DatosDeEncargo>(FormatoJson.Opciones) ?? throw new JsonException(), deLaCola: true);
}

public class EncargosAbiertos(IRepositorio repositorio) : IMotivoParaNoApagar
{
    public Funcion Funcion => Funcion.Encargos;

    public async Task<Motivo?> Buscar(Guid negocioId) =>
        await repositorio.EncargosAbiertos(negocioId) is > 0 and var abiertos ? new("encargos_abiertos", abiertos) : null;
}

public static class RutasDeEncargos
{
    public static void AddEncargos(this IServiceCollection servicios) => servicios
        .AddScoped<Encargos>()
        .AddScoped<IOperacionDeCola, EncargoDeLaCola>()
        .AddScoped<IMotivoParaNoApagar, EncargosAbiertos>();

    public static void MapEncargos(this RouteGroupBuilder negocio)
    {
        negocio.MapGet("/clientes", async (Sesion sesion, IRepositorio repositorio) =>
            (await repositorio.Clientes(sesion.NegocioId)).Select(Vista));
        negocio.MapPut("/clientes/{id:guid}", async (Guid id, DatosDeCliente datos, Encargos encargos) =>
            Vista(await encargos.Registrar(id, datos)));

        // Sin .Requiere: también la usa lo que se anotó sin conexión.
        negocio.MapPut("/fotos/{id:guid}", async (Guid id, HttpRequest pedido, Encargos encargos) =>
        {
            await encargos.GuardarFoto(id, pedido.Body);
            return new { id };
        });
        negocio.MapGet("/fotos/{id:guid}", async (Guid id, Sesion sesion, IRepositorio repositorio) =>
            await repositorio.Foto(sesion.NegocioId, id) is { } foto
                ? Results.Bytes(foto.Datos, foto.Tipo)
                : throw new Rechazo("foto_desconocida", StatusCodes.Status404NotFound));

        negocio.MapGet("/encargos", async (Sesion sesion, IRepositorio repositorio) =>
        {
            var conCodigos = await CodigosDelProveedor.SeVen(sesion, repositorio);
            return (await repositorio.Encargos(sesion.NegocioId)).Select(e => Vista(e, sesion.Usuario.Rol, conCodigos));
        });
        negocio.MapPut("/encargos/{id:guid}", async (
            Guid id, DatosDeEncargo datos, Encargos encargos, Sesion sesion, IRepositorio repositorio) =>
        {
            await encargos.Anotar(id, datos, deLaCola: false);
            return await Uno(id, sesion, repositorio);
        }).Requiere(Funcion.Encargos);
        negocio.MapPut("/encargos/{id:guid}/lineas/{lineaId:guid}/precio", async (
            Guid id, Guid lineaId, NuevoPrecio nuevo, Encargos encargos, Sesion sesion, IRepositorio repositorio) =>
        {
            await encargos.CambiarPrecio(id, lineaId, nuevo.Precio, nuevo.Antes);
            return await Uno(id, sesion, repositorio);
        }).SoloDueno().Requiere(Funcion.Encargos);
        // También el Cajero: la respuesta no lleva costos.
        negocio.MapPut("/encargos/{id:guid}/lineas/{lineaId:guid}/llego", async (
            Guid id, Guid lineaId, Encargos encargos, Sesion sesion, IRepositorio repositorio) =>
        {
            await encargos.MarcarLlego(id, lineaId);
            return await Uno(id, sesion, repositorio);
        }).Requiere(Funcion.Encargos);

        // Con el porcentaje y el precio se sabría el costo: tampoco lo ve el Cajero.
        // Sin .Requiere: es un dato del Negocio y cambiarlo no toca ningún Encargo.
        negocio.MapGet("/porcentaje-sugerido", async (Sesion sesion, IRepositorio repositorio) =>
            new PorcentajeSugerido(await repositorio.PorcentajeSugerido(sesion.NegocioId))).SoloDueno();
        negocio.MapPut("/porcentaje-sugerido", async (PorcentajeSugerido nuevo, Encargos encargos) =>
        {
            await encargos.CambiarPorcentaje(nuevo.Porcentaje);
            return nuevo;
        }).SoloDueno();
    }

    /// <summary>Antes: el precio que veía el Dueño al decidir.</summary>
    private record NuevoPrecio(decimal Precio, decimal? Antes = null);

    private record PorcentajeSugerido(decimal Porcentaje);

    internal static async Task<object> Uno(Guid id, Sesion sesion, IRepositorio repositorio) =>
        Vista((await repositorio.Encargos(sesion.NegocioId)).Single(e => e.Id == id), sesion.Usuario.Rol,
            await CodigosDelProveedor.SeVen(sesion, repositorio));

    internal static object Vista(Cliente c) => new
    {
        c.Id,
        c.Nombre,
        c.Telefono,
        c.PuedeFiar,
        c.Limite,
        c.Saldo,
        SaldoEn = DateTime.UtcNow, // para decir de cuándo es cuando la Caja se quede sin conexión
    };

    /// <summary>
    /// La única forma en que un Encargo sale del servidor: sin costos para el Cajero, y sin los códigos
    /// si <see cref="CodigosDelProveedor.SeVen"/> dice que no.
    /// </summary>
    internal static object Vista(Encargo e, Rol rol, bool conCodigos) => new
    {
        e.Id,
        e.ClienteId,
        e.Nota,
        e.AnotadoEn,
        Lineas = e.Lineas.Select(l => new
        {
            l.Id,
            l.ProductoId,
            l.Descripcion,
            l.Cantidad,
            l.Precio,
            CostoEstimado = rol == Rol.Dueno ? l.CostoEstimado : null,
            Costo = rol == Rol.Dueno ? l.Costo : null,
            l.Enlace,
            l.FotoId,
            l.Estado,
            EnExistencias = l.EntradaNumero is not null,
            l.Cambios,
            Codigos = conCodigos ? l.Codigos : [],
        }),
        Anticipos = e.Anticipos.Select(a => new
        {
            a.Id,
            a.Numero,
            a.Monto,
            a.Metodo,
            a.Referencia,
            a.FotoId,
            a.Usuario,
            a.RecibidoEn,
            a.Total,
            a.Dejado,
        }),
        Ventas = e.Ventas.Select(RutasDeVentas.Vista),
        Devueltos = e.Devueltos.Select(RutasDeVentas.Vista),
        Cancelacion = RutasDeCancelaciones.Vista(e),
    };
}
