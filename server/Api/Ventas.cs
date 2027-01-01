using System.Text.Json;
using Pos.Repositorio;

namespace Pos;

/// <summary>Lo que manda la Caja al entregar, igual por la ruta y por la cola. Lo demás de cada línea lo sabe el servidor.</summary>
public record DatosDeVenta(
    Guid EncargoId, Guid TurnoId, string Numero, DateTimeOffset VendidaEn, IReadOnlyList<DatosDeLineaVendida> Lineas,
    IReadOnlyList<DatosDePago> Pagos, decimal? SaldoNuevo = null, DatosDeDevuelto? Devuelto = null);

public record DatosDeLineaVendida(Guid Id, decimal Precio);

public record DatosDePago(
    FormaDePago Forma, decimal Monto, decimal? Recibido = null, string? Referencia = null, Guid? FotoId = null);

/// <summary>Lo que sobró y se devolvió en la misma entrega.</summary>
public record DatosDeDevuelto(Guid Id, decimal Monto, MetodoDePago Metodo);

/// <summary>Lo que sobró y se devolvió después.</summary>
public record DatosDeDevolucion(Guid EncargoId, Guid TurnoId, decimal Monto, MetodoDePago Metodo, DateTimeOffset DevueltoEn);

public record DatosDeFiado(bool PuedeFiar, decimal? Limite = null);

/// <summary>Reglas para entregar un Encargo y cobrarlo, devolver lo que sobra y fiar.</summary>
public class Ventas(Sesion sesion, IRepositorio repositorio)
{
    /// <summary>
    /// Por la cola las cosas y el dinero ya cambiaron de manos: se guarda con el precio que se cobró, aunque otra Caja
    /// haya entregado lo mismo, usado el Anticipo o pasado el Límite. Lo que no cuadra queda a la vista en lo dejado.
    /// </summary>
    public async Task Entregar(Guid id, DatosDeVenta datos, bool deLaCola)
    {
        Encargos.Exigir(datos.Lineas.Count is > 0 and <= 100 && datos.Lineas.All(l => l is not null)
            && datos.Lineas.DistinctBy(l => l.Id).Count() == datos.Lineas.Count);
        Encargos.Exigir(datos.Pagos.Count > 0 && datos.Pagos.All(p => p is not null)
            && datos.Pagos.DistinctBy(p => p.Forma).Count() == datos.Pagos.Count);
        Encargos.Exigir(datos.SaldoNuevo is not { } saldo || Anticipos.EsSuma(saldo));
        foreach (var l in datos.Lineas) Encargos.ExigirPrecio(l.Precio);

        var turno = await ElTurno(datos.TurnoId, deLaCola);
        Encargos.Exigir(turno.EsSuNumero(datos.Numero));
        var pagos = new List<Pago>();
        var conComprobante = await repositorio.MetodosConComprobante(sesion.NegocioId);
        foreach (var p in datos.Pagos)
        {
            Encargos.Exigir(p.Monto > 0 && Anticipos.EsSuma(p.Monto));
            Encargos.Exigir(p.Recibido is not { } recibido
                || (p.Forma == FormaDePago.Efectivo && recibido >= p.Monto && Anticipos.EsSuma(recibido)));
            if (p.FotoId is { } foto && await repositorio.Foto(sesion.NegocioId, foto) is null)
                throw new Rechazo("foto_desconocida");
            var pago = new Pago(p.Forma, p.Monto, p.Recibido, Encargos.Texto(p.Referencia, 100), p.FotoId);
            if (!deLaCola && pago.Referencia is null && pago.FotoId is null
                && conComprobante.Any(m => m.ToString() == pago.Forma.ToString()))
                throw new Rechazo("falta_comprobante");
            pagos.Add(pago);
        }

        var en = Anticipos.NoFutura(datos.VendidaEn);
        if (datos.Devuelto is { } d)
        {
            Encargos.ExigirPrecio(d.Monto);
            Encargos.Exigir(d.Metodo != MetodoDePago.SaldoAFavor);
        }
        var rechazo = await repositorio.CrearVenta(new(
            sesion.NegocioId, id, datos.EncargoId, turno.Id, datos.Numero, sesion.Usuario.Id, en,
            [.. datos.Lineas.Select(l => new LineaVendida(l.Id, l.Precio))], pagos)
        {
            SaldoNuevo = datos.SaldoNuevo,
            Devuelto = datos.Devuelto is { } devuelto
                ? new(sesion.NegocioId, devuelto.Id, datos.EncargoId, turno.Id, devuelto.Monto, devuelto.Metodo,
                    sesion.Usuario.Id, en)
                : null,
        }, yaPaso: deLaCola);
        if (rechazo is not null) throw new Rechazo(rechazo);
    }

    /// <summary>Por la cola el dinero ya se entregó: se guarda aunque sea más de lo que sobra, y queda por cobrar.</summary>
    public async Task Devolver(Guid id, DatosDeDevolucion datos, bool deLaCola)
    {
        Encargos.ExigirPrecio(datos.Monto);
        Encargos.Exigir(datos.Metodo != MetodoDePago.SaldoAFavor); // eso solo pasa al cancelar
        var turno = await ElTurno(datos.TurnoId, deLaCola);
        var rechazo = await repositorio.DevolverAnticipo(new(
            sesion.NegocioId, id, datos.EncargoId, turno.Id, datos.Monto, datos.Metodo, sesion.Usuario.Id,
            Anticipos.NoFutura(datos.DevueltoEn)), soloSiSobra: !deLaCola);
        if (rechazo is not null) throw new Rechazo(rechazo);
    }

    public async Task CambiarFiado(Guid clienteId, DatosDeFiado datos)
    {
        Encargos.Exigir(datos.Limite is not { } limite || (limite >= 0 && Anticipos.EsSuma(limite) && limite < 1_000_000_000m));
        if (!await repositorio.CambiarFiado(sesion.NegocioId, clienteId, datos.PuedeFiar, datos.Limite))
            throw new Rechazo("cliente_desconocido");
    }

    private async Task<Turno> ElTurno(Guid turnoId, bool deLaCola)
    {
        var turno = await repositorio.Turno(sesion.NegocioId, turnoId) ?? throw new Rechazo("turno_desconocido");
        return !deLaCola && turno.Corte is not null ? throw new Rechazo("turno_cerrado") : turno;
    }
}

public class VentaDeLaCola(Ventas ventas) : IOperacionDeCola
{
    public string Tipo => "venta";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) => ventas.Entregar(
        id, datos.Deserialize<DatosDeVenta>(FormatoJson.Opciones) ?? throw new JsonException(), deLaCola: true);
}

public class DevolucionDeLaCola(Ventas ventas) : IOperacionDeCola
{
    public string Tipo => "devolucion_de_anticipo";

    public Task Aplicar(Sesion sesion, Guid id, JsonElement datos) => ventas.Devolver(
        id, datos.Deserialize<DatosDeDevolucion>(FormatoJson.Opciones) ?? throw new JsonException(), deLaCola: true);
}

public static class RutasDeVentas
{
    public static void AddVentas(this IServiceCollection servicios) => servicios
        .AddScoped<Ventas>()
        .AddScoped<IOperacionDeCola, VentaDeLaCola>()
        .AddScoped<IOperacionDeCola, DevolucionDeLaCola>();

    public static void MapVentas(this RouteGroupBuilder negocio)
    {
        negocio.MapPut("/ventas/{id:guid}", async (
            Guid id, DatosDeVenta datos, Ventas ventas, Sesion sesion, IRepositorio repositorio) =>
        {
            await ventas.Entregar(id, datos, deLaCola: false);
            return await EncargoYCliente(datos.EncargoId, sesion, repositorio);
        }).Requiere(Funcion.Encargos);
        negocio.MapPut("/anticipos-devueltos/{id:guid}", async (
            Guid id, DatosDeDevolucion datos, Ventas ventas, Sesion sesion, IRepositorio repositorio) =>
        {
            await ventas.Devolver(id, datos, deLaCola: false);
            return await RutasDeEncargos.Uno(datos.EncargoId, sesion, repositorio);
        }).Requiere(Funcion.Encargos);

        // El Fiado no es de una Función opcional.
        negocio.MapPut("/clientes/{id:guid}/fiado", async (
            Guid id, DatosDeFiado datos, Ventas ventas, Sesion sesion, IRepositorio repositorio) =>
        {
            await ventas.CambiarFiado(id, datos);
            return await ElCliente(id, sesion, repositorio);
        }).SoloDueno();
        negocio.MapPut("/limite-de-fiado", async (CambioDeLimite cambio, Sesion sesion, IRepositorio repositorio) =>
        {
            await repositorio.GuardarLimiteBloquea(sesion.NegocioId, cambio.Bloquea);
            return cambio;
        }).SoloDueno();
    }

    /// <summary>Cómo quedaron los dos, para quien lo pidió.</summary>
    internal static async Task<object> EncargoYCliente(Guid encargoId, Sesion sesion, IRepositorio repositorio)
    {
        var encargo = (await repositorio.Encargos(sesion.NegocioId)).Single(e => e.Id == encargoId);
        return new
        {
            Encargo = RutasDeEncargos.Vista(encargo, sesion.Usuario.Rol, await CodigosDelProveedor.SeVen(sesion, repositorio)),
            Cliente = await ElCliente(encargo.ClienteId, sesion, repositorio),
        };
    }

    /// <summary>Una Venta para la app. Sin Costo: por aquí también la ve el Cajero.</summary>
    internal static object Vista(Venta v) => new
    {
        v.Id,
        v.Numero,
        v.Usuario,
        v.VendidaEn,
        Lineas = v.Lineas.Select(l => new { l.Id, l.Descripcion, l.Cantidad, l.Precio, l.Repetida }),
        Pagos = v.Pagos.Select(p => new { p.Forma, p.Monto, p.Recibido, p.Referencia, p.FotoId }),
        v.Total,
        v.AnticipoUsado,
        v.SaldoNuevo,
    };

    internal static object Vista(AnticipoDevuelto d) => new { d.Id, d.Monto, d.Metodo, d.Usuario, d.DevueltoEn };

    private static async Task<object> ElCliente(Guid id, Sesion sesion, IRepositorio repositorio) =>
        RutasDeEncargos.Vista((await repositorio.Clientes(sesion.NegocioId)).Single(c => c.Id == id));

    private record CambioDeLimite(bool Bloquea);
}
