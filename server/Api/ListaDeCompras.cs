using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

/// <summary>Una cosa de la Lista de compras: una línea de un Encargo, o un Producto para la tienda.</summary>
public record Cosa(Guid? EncargoId, Guid? LineaId, Guid? ProductoId)
{
    public static Cosa DeEncargo(Guid encargoId, Guid lineaId) => new(encargoId, lineaId, null);
    public static Cosa DeLaTienda(Guid productoId) => new(null, null, productoId);
}

public enum EstadoEnLista { PorComprar, Comprado, NoHabia }

/// <summary>
/// Lo demás solo va con Comprado, y queda fijo aunque después cambie lo que sugiere la lista. La Cantidad es de lo de la
/// tienda; la de un Encargo es la de su línea. El Precio es lo que de verdad se pagó por cada uno: no cambia el Costo,
/// el último precio ni el precio al Cliente.
/// </summary>
public record Marca(EstadoEnLista Estado, decimal? Cantidad = null, Guid? ProveedorId = null, decimal? Precio = null);

/// <summary>Cuánto comprar de un Producto para la tienda (nula: lo que sugiera la lista) y si se agregó a mano.</summary>
public record DeLaTienda(decimal? Cantidad, bool Agregado);

/// <summary>
/// Un cambio a una cosa del Viaje abierto, hecho en un dispositivo, quizá sin conexión. Cada parte es independiente y en
/// cada una gana el cambio hecho más tarde (En), no el que llega de último.
/// </summary>
public record CambioDeLista(Cosa Cosa, DateTime En)
{
    public Marca? Marca { get; init; }
    /// <summary>Con quién se va a comprar en este Viaje. No cambia al Proveedor habitual.</summary>
    public Guid? ProveedorId { get; init; }
    public DeLaTienda? DeLaTienda { get; init; }
}

public enum ResultadoDeCambio
{
    Hecho,
    FuncionApagada,
    NoExiste,
    /// <summary>Ya está en la tienda o se entregó: no se quita de comprado.</summary>
    YaLlego,
    /// <summary>Es una compra, pero un cambio más nuevo la dejó sin comprar. No se guardó.</summary>
    HayUnoMasNuevo,
    /// <summary>Sigue comprada, pero un cambio más nuevo le dejó otro precio. Este no se guardó.</summary>
    HayOtroPrecio,
}

/// <summary>
/// Lo único que se guarda de la lista: lo marcado, lo agregado a mano y los cambios de Proveedor y Cantidad de un Viaje.
/// La lista completa la calcula la app. Cada parte recuerda cuándo se hizo su último cambio.
/// </summary>
public record LineaDelViaje(Cosa Cosa)
{
    public Marca? Marca { get; init; }
    public DateTime? MarcaEn { get; init; }
    public Guid? ProveedorId { get; init; }
    public DateTime? ProveedorEn { get; init; }
    public DeLaTienda? DeLaTienda { get; init; }
    public DateTime? DeLaTiendaEn { get; init; }

    public bool Comprada => Marca?.Estado == EstadoEnLista.Comprado;

    /// <summary>Cómo queda con el cambio. <paramref name="deEncargo"/> es el estado de su línea, si es de un Encargo.</summary>
    public (LineaDelViaje Linea, ResultadoDeCambio Resultado) Con(CambioDeLista cambio, DateTime ahora, EstadoDeLinea? deEncargo)
    {
        // Un reloj adelantado no debe ganarle a todo lo que venga después.
        var en = cambio.En < ahora ? cambio.En : ahora;
        var nueva = this;
        if (cambio.Marca is { } marca)
        {
            if (!(MarcaEn > en))
            {
                if (Comprada && marca.Estado != EstadoEnLista.Comprado && deEncargo is { } estado && estado.YaLlego())
                    return (this, ResultadoDeCambio.YaLlego);
                nueva = nueva with { Marca = marca, MarcaEn = en };
            }
            else if (marca.Estado == EstadoEnLista.Comprado && !Comprada)
            {
                return (this, ResultadoDeCambio.HayUnoMasNuevo);
            }
            else if (marca.Precio is { } precio && precio != Marca?.Precio)
            {
                return (this, ResultadoDeCambio.HayOtroPrecio);
            }
        }
        if (cambio.ProveedorId is { } proveedor && !(ProveedorEn > en))
            nueva = nueva with { ProveedorId = proveedor, ProveedorEn = en };
        if (cambio.DeLaTienda is { } deLaTienda && !(DeLaTiendaEn > en))
            nueva = nueva with { DeLaTienda = deLaTienda, DeLaTiendaEn = en };
        return (nueva, ResultadoDeCambio.Hecho);
    }
}

/// <summary>Lo que manda la app, igual por la ruta y por la cola.</summary>
public record DatosDeCambioDeLista(
    DateTimeOffset En, Guid? EncargoId = null, Guid? LineaId = null, Guid? ProductoId = null,
    Marca? Marca = null, Guid? ProveedorId = null, DeLaTienda? DeLaTienda = null);

public record NuevoMinimo(decimal? Minimo);

/// <summary>Reglas de la Lista de compras.</summary>
public class ListaDeCompras(Sesion sesion, IRepositorio repositorio)
{
    private const decimal Maximo = 1_000_000_000m;

    /// <summary>Devuelve cómo quedó la cosa.</summary>
    public async Task<LineaDelViaje> Cambiar(Guid id, DatosDeCambioDeLista datos, bool deLaCola)
    {
        // Los precios de compra son solo del Dueño; la cola no pasa por .SoloDueno().
        if (sesion.Usuario.Rol != Rol.Dueno) throw new Rechazo("solo_dueno", StatusCodes.Status403Forbidden);
        var cosa = new Cosa(datos.EncargoId, datos.LineaId, datos.ProductoId);
        var deLaTienda = cosa.ProductoId is not null;
        Exigir(deLaTienda ? cosa is { EncargoId: null, LineaId: null } : cosa is { EncargoId: not null, LineaId: not null });
        Exigir(datos.Marca is not null || datos.ProveedorId is not null || datos.DeLaTienda is not null);
        if (datos.Marca is { } marca)
        {
            var comprado = marca.Estado == EstadoEnLista.Comprado;
            // La Cantidad de un Encargo es la que pidió el Cliente.
            Exigir(comprado && deLaTienda ? Sirve(marca.Cantidad, 3) : marca.Cantidad is null);
            Exigir(marca.Precio is null || (comprado && Sirve(marca.Precio, 2)));
            Exigir(comprado || marca.ProveedorId is null);
        }
        if (datos.DeLaTienda is { } plan) Exigir(deLaTienda && (plan.Cantidad is null || Sirve(plan.Cantidad, 3)));

        var proveedores = (await repositorio.Proveedores(sesion.NegocioId)).Select(p => p.Id).ToHashSet();
        foreach (var proveedor in new[] { datos.ProveedorId, datos.Marca?.ProveedorId })
            if (proveedor is { } p && !proveedores.Contains(p)) throw new Rechazo("proveedor_desconocido");

        var cambio = new CambioDeLista(cosa, datos.En.UtcDateTime)
        {
            Marca = datos.Marca,
            ProveedorId = datos.ProveedorId,
            DeLaTienda = datos.DeLaTienda,
        };
        var resultado = await repositorio.CambiarLista(sesion.NegocioId, id, cambio, soloSiEstaEncendida: !deLaCola);
        return resultado switch
        {
            ResultadoDeCambio.Hecho => (await repositorio.LineasDelViaje(sesion.NegocioId)).Single(l => l.Cosa == cosa),
            ResultadoDeCambio.FuncionApagada => throw new Rechazo("funcion_apagada"),
            ResultadoDeCambio.NoExiste => throw new Rechazo(deLaTienda ? "producto_desconocido" : "linea_desconocida"),
            ResultadoDeCambio.YaLlego => throw new Rechazo("ya_llego"),
            ResultadoDeCambio.HayUnoMasNuevo => throw new Rechazo("cambio_mas_nuevo"),
            ResultadoDeCambio.HayOtroPrecio => throw new Rechazo("otro_precio_mas_nuevo"),
            _ => throw new InvalidOperationException($"{resultado}"),
        };
    }

    public async Task PonerMinimo(Guid productoId, decimal? minimo)
    {
        Exigir(minimo is null or (>= 0 and < Maximo) && (minimo is null || decimal.Round(minimo.Value, 3) == minimo));
        if (!await repositorio.GuardarMinimo(sesion.NegocioId, productoId, minimo))
            throw new Rechazo("producto_desconocido", StatusCodes.Status404NotFound);
    }

    private static bool Sirve(decimal? numero, int decimales) =>
        numero is > 0 and < Maximo && decimal.Round(numero.Value, decimales) == numero;

    private static void Exigir(bool cumple)
    {
        if (!cumple) throw new Rechazo("datos_invalidos", StatusCodes.Status400BadRequest);
    }
}

/// <summary>Un cambio a la lista hecho sin conexión.</summary>
public class CambioDeListaDeLaCola(ListaDeCompras lista) : IOperacionDeCola
{
    public string Tipo => "lista_de_compras";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) => lista.Cambiar(
        id, datos.Deserialize<DatosDeCambioDeLista>(FormatoJson.Opciones) ?? throw new JsonException(), deLaCola: true);
}

public class CosasCompradas(IRepositorio repositorio) : IMotivoParaNoApagar
{
    public Funcion Funcion => Funcion.Compras;

    public async Task<Motivo?> Buscar(Guid negocioId) =>
        await repositorio.CosasCompradas(negocioId) is > 0 and var compradas ? new("cosas_compradas", compradas) : null;
}

public static class RutasDeListaDeCompras
{
    public static void AddListaDeCompras(this IServiceCollection servicios) => servicios
        .AddScoped<ListaDeCompras>()
        .AddScoped<IOperacionDeCola, CambioDeListaDeLaCola>()
        .AddScoped<IMotivoParaNoApagar, CosasCompradas>();

    public static void MapListaDeCompras(this RouteGroupBuilder negocio)
    {
        // En una sola respuesta, porque la señal es débil: todo lo que la app necesita para calcular la lista sin conexión.
        // Los Encargos y el catálogo ya los baja aparte.
        negocio.MapGet("/lista-de-compras", async (Sesion sesion, IRepositorio repositorio) =>
        {
            // En este orden: lo que se agregue en medio no nombra a un Proveedor que falte.
            var lineas = await repositorio.LineasDelViaje(sesion.NegocioId);
            var deProductos = await repositorio.ProveedoresDeProductos(sesion.NegocioId);
            return new
            {
                Lineas = lineas.Select(Ver),
                DeProductos = deProductos,
                Proveedores = (await repositorio.Proveedores(sesion.NegocioId))
                    .Select(p => new { p.Id, p.Nombre, p.Telefono, p.Nota }),
                Existencias = (await repositorio.Existencias(sesion.NegocioId)).ToDictionary(e => e.ProductoId, e => e.Cantidad),
                Minimos = await repositorio.Minimos(sesion.NegocioId),
                Codigos = await CodigosDelProveedor.SeVen(sesion, repositorio)
                    ? await repositorio.CodigosDeProductos(sesion.NegocioId)
                    : new Dictionary<Guid, IReadOnlyList<CodigoEnProveedor>>(),
            };
        }).SoloDueno().Requiere(Funcion.Compras);
        negocio.MapPut("/lista-de-compras/cambios/{id:guid}", async (Guid id, DatosDeCambioDeLista datos, ListaDeCompras lista) =>
            Ver(await lista.Cambiar(id, datos, deLaCola: false))).SoloDueno().Requiere(Funcion.Compras);

        // Sin .Requiere: el Mínimo es de las Existencias, no de Compras.
        negocio.MapPut("/productos/{productoId:guid}/minimo", async (Guid productoId, NuevoMinimo nuevo, ListaDeCompras lista) =>
        {
            await lista.PonerMinimo(productoId, nuevo.Minimo);
            return nuevo;
        }).SoloDueno();
    }

    private static object Ver(LineaDelViaje l) => new
    {
        l.Cosa.EncargoId,
        l.Cosa.LineaId,
        l.Cosa.ProductoId,
        l.Marca,
        l.MarcaEn,
        l.ProveedorId,
        l.ProveedorEn,
        l.DeLaTienda,
        l.DeLaTiendaEn,
    };
}
