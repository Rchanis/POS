namespace Pos.Api.Tests.Apoyo;

/// <summary>Operaciones de la cola de la Caja, con la forma que les da el motor de la Caja.</summary>
public static class Operaciones
{
    public static object Venta(Guid id, string numero, Guid turnoId, decimal total, string fechaHora = "2026-12-15T09:30:00-06:00",
        Guid? productoId = null, decimal cantidad = 1, decimal precio = 0, Guid? usuarioId = null) => new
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
            regimen = "General",
            turnoId,
            usuarioId = usuarioId ?? Guid.NewGuid(),
            usuarioNombre = "Don Beto",
            receptor = new { tipo = "CF", documento = (string?)null, nombre = (string?)null },
            lineas = new[]
            {
                new
                {
                    productoId = productoId ?? Guid.NewGuid(),
                    presentacionId = (Guid?)null,
                    descripcion = "Refresco",
                    cantidad,
                    unidad = "pza",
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
            pagos = new[] { new { metodo = "Efectivo", monto = total, recibido = total, comprobante = (object?)null } },
            vuelto = 0m,
            total,
            gravable = Math.Round(total / 1.12m, 2),
            iva = total - Math.Round(total / 1.12m, 2),
            estado = "vigente",
            marcas = Array.Empty<string>(),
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
