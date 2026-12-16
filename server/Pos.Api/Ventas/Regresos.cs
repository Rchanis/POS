using Pos.Api.Dominio;
using Pos.Api.Repositorios;

namespace Pos.Api.Ventas;

/// <summary>
/// Lo vendido que regresa a Existencias (Anulación o Devolución). El movimiento lleva el Costo guardado en la línea;
/// el Costo promedio del Producto no cambia.
/// </summary>
public static class Regresos
{
    /// <summary>Baja el Saldo del Cliente con un movimiento visible en su Estado de cuenta. Devuelve el Saldo nuevo.</summary>
    public static async Task<decimal> BajarSaldo(
        IRepositorios repos, Guid negocioId, Guid clienteId, decimal monto, string tipo, Guid referenciaId, string numero, DateTimeOffset fecha)
    {
        var cliente = (await repos.Clientes.Obtener(negocioId, clienteId))!;
        cliente = cliente with { Saldo = cliente.Saldo - monto, SaldoAl = fecha };
        await repos.Clientes.Guardar(negocioId, cliente);
        await repos.Cuentas.Guardar(negocioId, new MovimientoDeCuenta
        {
            Id = Guid.NewGuid(), ClienteId = clienteId, Tipo = tipo, Monto = -monto, SaldoDespues = cliente.Saldo,
            ReferenciaId = referenciaId, Numero = numero, FechaHora = fecha,
        });
        return cliente.Saldo;
    }

    public static async Task RegresarAExistencias(
        IRepositorios repos, Guid negocioId, Venta venta, IEnumerable<(LineaVenta Linea, decimal Cantidad)> lineas,
        string tipo, Guid referenciaId, Guid usuarioId, string usuarioNombre, DateTimeOffset fecha)
    {
        foreach (var (linea, cantidadVendida) in lineas)
        {
            if (linea.ProductoId is not { } productoId || await repos.Productos.Obtener(negocioId, productoId) is not { } producto) continue;
            if (!producto.LlevaExistencias) continue;
            var equivalencia = Existencias.EquivalenciaDeLinea(producto, linea);
            var cantidad = cantidadVendida * equivalencia;
            // La línea guardó Costo × Equivalencia; regresa al Costo por Unidad base de ese momento.
            var costo = linea.Costo is { } c && equivalencia != 0 ? c / equivalencia : (decimal?)null;
            producto = producto with { Existencias = producto.Existencias + cantidad };
            await repos.Productos.Guardar(negocioId, producto);
            await repos.Movimientos.Guardar(negocioId, new MovimientoInventario
            {
                Id = Guid.NewGuid(), ProductoId = productoId, Tipo = tipo, ReferenciaId = referenciaId,
                Cantidad = cantidad, ExistenciasDespues = producto.Existencias, Costo = costo,
                UsuarioId = usuarioId, UsuarioNombre = usuarioNombre, FechaHora = fecha, DeQuien = venta.Numero,
            });
        }
    }
}
