using Pos.Api.Catalogo;
using Pos.Api.Http;
using Pos.Api.Repositorios;

namespace Pos.Api.Reportes;

/// <summary>
/// Ticket 48: toda la información del Negocio en un Excel, una hoja por tema, para que el Dueño tenga su propio respaldo.
/// Funciona también en Solo consulta.
/// </summary>
public static class ExportarTodo
{
    public static void Mapear(IEndpointRouteBuilder rutas) =>
        rutas.GrupoDelNegocio().MapGet("/exportar", async (Guid negocioId, IRepositorios repos) =>
        {
            var negocio = (await repos.Negocios.Obtener(negocioId))!;
            return Excel.Archivo($"{negocio.Nombre} - toda la información", await Hojas(repos, negocioId));
        }).SoloDueno();

    public static async Task<HojaExcel[]> Hojas(IRepositorios repos, Guid negocioId)
    {
        var cajas = (await repos.Dispositivos.Todos(negocioId)).ToDictionary(d => d.Id, d => d.Nombre);
        var usuarios = await repos.Usuarios.Todos(negocioId);
        var nombres = usuarios.ToDictionary(u => u.Id, u => u.Nombre);
        var clientes = await repos.Clientes.Todos(negocioId);
        var nombreCliente = clientes.ToDictionary(c => c.Id, c => c.Nombre);
        var ventas = (await repos.Ventas.Todos(negocioId)).OrderBy(v => v.FechaHora).ToList();
        var productos = (await repos.Productos.Todos(negocioId)).ToDictionary(p => p.Id, p => p.Nombre);

        return
        [
            await Importacion.HojaDelCatalogo(repos, negocioId, "Productos"),
            new("Ventas",
            [
                ["Número", "Fecha", "Caja", "Cajero", "Receptor", "Documento", "Cliente", "Total", "Gravable", "IVA", "Pagos", "Vuelto", "Estado", "Marcas", "FEL"],
                .. ventas.Select(v => (IReadOnlyList<object?>)[v.Numero, v.FechaHora, cajas.GetValueOrDefault(v.CajaId), v.UsuarioNombre, v.Receptor.Nombre ?? v.Receptor.Tipo,
                    v.Receptor.Documento, v.ClienteId is { } c ? nombreCliente.GetValueOrDefault(c) : null, v.Total, v.Gravable, v.Iva,
                    string.Join(", ", v.Pagos.Select(p => $"{p.Metodo} {p.Monto:0.00}")), v.Vuelto, v.Estado, string.Join(", ", v.Marcas), v.Fel.Numero]),
            ]),
            new("Líneas de venta",
            [
                ["Venta", "Fecha", "Descripción", "Cantidad", "Unidad", "Precio de lista", "Precio cobrado", "Descuento", "Total", "Costo", "Nota"],
                .. ventas.SelectMany(v => v.Lineas.Select(l => (IReadOnlyList<object?>)[v.Numero, v.FechaHora, l.Descripcion, l.Cantidad, l.Unidad,
                    l.PrecioLista, l.PrecioCobrado, l.Descuento, l.Total, l.Costo, l.Nota])),
            ]),
            new("Clientes",
            [
                ["Nombre", "Teléfono", "NIT o CUI", "Puede fiar", "Límite de Fiado", "Saldo", "Activo", "Nota"],
                .. clientes.OrderBy(c => c.Nombre).Select(c => (IReadOnlyList<object?>)[c.Nombre, c.Telefono, c.NitCui, c.PuedeFiar, c.LimiteFiado, c.Saldo, c.Activo, c.Nota]),
            ]),
            new("Movimientos de cuenta",
            [
                ["Cliente", "Fecha", "Tipo", "Número", "Monto", "Saldo después", "Método"],
                .. (await repos.Cuentas.Todos(negocioId)).OrderBy(m => m.FechaHora).Select(m => (IReadOnlyList<object?>)[nombreCliente.GetValueOrDefault(m.ClienteId),
                    m.FechaHora, m.Tipo, m.Numero, m.Monto, m.SaldoDespues, m.Metodo]),
            ]),
            new("Inventario",
            [
                ["Producto", "Fecha", "Tipo", "Motivo", "Cantidad", "Existencias después", "Costo", "Quién", "De quién", "Nota"],
                .. (await repos.Movimientos.Todos(negocioId)).OrderBy(m => m.FechaHora).Select(m => (IReadOnlyList<object?>)[productos.GetValueOrDefault(m.ProductoId),
                    m.FechaHora, m.Tipo, m.Motivo, m.Cantidad, m.ExistenciasDespues, m.Costo, m.UsuarioNombre, m.DeQuien, m.Nota]),
            ]),
            new("Turnos y cortes",
            [
                ["Caja", "Abierto", "Fondo inicial", "Corte", "Esperado", "Contado", "Diferencia", "Se queda", "Forzado", "Notas"],
                .. (await repos.Turnos.Todos(negocioId)).OrderBy(t => t.AbiertoEn).Select(t => (IReadOnlyList<object?>)[cajas.GetValueOrDefault(t.CajaId), t.AbiertoEn,
                    t.FondoInicial, t.Corte?.FechaHora, t.Corte?.Esperado, t.Corte?.Contado, t.Corte?.Diferencia, t.Corte?.SeQueda, t.Corte?.Forzado,
                    string.Join(" / ", t.NotasDelCorte.Select(n => n.Texto))]),
            ]),
            new("Usuarios",
            [
                ["Nombre", "Correo", "Rol", "Activo", "Titular"],
                .. usuarios.OrderBy(u => u.Nombre).Select(u => (IReadOnlyList<object?>)[u.Nombre, u.Correo, u.Rol == Dominio.Rol.Dueno ? "Dueño" : "Cajero", u.Activo, u.Titular]),
            ]),
        ];
    }
}
