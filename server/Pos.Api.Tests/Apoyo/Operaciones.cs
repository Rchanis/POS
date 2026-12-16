namespace Pos.Api.Tests.Apoyo;

/// <summary>Operaciones de la cola de la Caja, con la forma que les da el motor de la Caja.</summary>
public static class Operaciones
{
    public static object Venta(Guid id, string numero, Guid turnoId, decimal total, string fechaHora = "2026-12-15T09:30:00-06:00",
        Guid? productoId = null, decimal cantidad = 1, decimal precio = 0, Guid? usuarioId = null,
        Guid? presentacionId = null, string unidad = "pza", object? receptor = null, Guid? clienteId = null, object[]? pagos = null, string regimen = "General", string[]? marcas = null, decimal vuelto = 0m) => new
    {
        id,
        tipo = "venta",
        datos = new
        {
            id,
            cajaId = Guid.Empty,
            serie = numero.Split('-')[0],
            numero,
            fechaHora,
            moneda = "GTQ",
            regimen,
            turnoId,
            usuarioId = usuarioId ?? Guid.NewGuid(),
            usuarioNombre = "Don Beto",
            receptor = receptor ?? new { tipo = "CF", documento = (string?)null, nombre = (string?)null },
            clienteId,
            lineas = new[]
            {
                new
                {
                    productoId = productoId ?? Guid.NewGuid(),
                    presentacionId,
                    descripcion = "Refresco",
                    cantidad,
                    unidad,
                    nota = (string?)null,
                    precioLista = precio == 0 ? total : precio,
                    precioCobrado = precio == 0 ? total : precio,
                    descuento = 0m,
                    total,
                    gravable = Math.Round(total / 1.12m, 2),
                    iva = total - Math.Round(total / 1.12m, 2),
                    costo = (decimal?)null,
                    autorizadoPor = (Guid?)null,
                },
            },
            pagos = pagos ?? [new { metodo = "Efectivo", monto = total, recibido = (decimal?)total, comprobante = (object?)null }],
            vuelto,
            total,
            gravable = Math.Round(total / 1.12m, 2),
            iva = total - Math.Round(total / 1.12m, 2),
            estado = "vigente",
            marcas = marcas ?? [],
            fel = new { estado = (string?)null },
        },
    };

    public static object AperturaTurno(Guid turnoId, decimal fondo, string abiertoEn = "2026-12-15T08:00:00-06:00") => new
    {
        id = turnoId,
        tipo = "aperturaTurno",
        datos = new { id = turnoId, cajaId = Guid.Empty, abiertoEn, abiertoPor = Guid.NewGuid(), fondoInicial = fondo },
    };
}

public static class OperacionesDeTurno
{
    public static object Movimiento(Guid turnoId, string tipo, decimal monto, string motivo)
    {
        var id = Guid.NewGuid();
        return new
        {
            id,
            tipo = "movimientoEfectivo",
            datos = new { id, turnoId, tipo, monto, motivo, fechaHora = "2026-12-15T10:00:00-06:00", usuarioId = Guid.NewGuid() },
        };
    }

    public static object Corte(Guid turnoId, decimal esperado, decimal contado, decimal seQueda, Guid? id = null, Guid? usuarioId = null,
        string fechaHora = "2026-12-15T18:00:00-06:00")
    {
        var corteId = id ?? Guid.NewGuid();
        return new
        {
            id = corteId,
            tipo = "corteCaja",
            datos = new
            {
                id = corteId, turnoId, cajaId = Guid.Empty, fechaHora, usuarioId = usuarioId ?? Guid.NewGuid(),
                fondoInicial = 100m, esperado, contado, diferencia = contado - esperado, seQueda,
            },
        };
    }
}
