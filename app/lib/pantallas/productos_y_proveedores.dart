import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../caja/lista_de_compras.dart';
import '../textos/textos.dart';
import 'codigo_del_proveedor.dart';
import 'compras.dart';
import 'con_panel.dart';
import 'lista_de_compras.dart';
import 'piezas.dart';

/// Dónde se compra cada Producto: su Proveedor habitual y el último precio en cada uno.
class ProductosYProveedores extends StatefulWidget {
  const ProductosYProveedores({
    super.key,
    required this.caja,
    required this.datos,
    required this.cambiar,
  });

  final Caja caja;
  final DatosDeCompras datos;
  final Cambiar cambiar;

  @override
  State<ProductosYProveedores> createState() => _ProductosYProveedoresState();
}

class _ProductosYProveedoresState extends State<ProductosYProveedores> {
  String? _id;

  Inventario get _inventario => widget.caja.inventario;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final productos = widget.caja.productos;
    return PantallaConPanel(
      panelAbierto: _id != null,
      alVolver: () => setState(() => _id = null),
      contenido: productos.isEmpty
          ? Vacio(textos.productosVacio)
          : ListView.builder(
              itemCount: productos.length,
              itemBuilder: (context, i) {
                final producto = productos[i];
                final habitual = widget.datos
                    .deProducto(producto.id)
                    .firstOrNull;
                return Fila(
                  titulo: producto.nombre,
                  detalle: [
                    if (producto.porCompletar) textos.productoPorCompletar,
                    habitual == null
                        ? textos.sinProveedor
                        : widget.datos.proveedor(habitual.proveedorId).nombre,
                  ].join(' · '),
                  derecha: habitual == null ? null : UltimoPrecio(habitual),
                  elegida: producto.id == _id,
                  alTocar: () => setState(() => _id = producto.id),
                );
              },
            ),
      panel: _id == null
          ? Vacio(textos.productosPanelVacio)
          : _detalle(textos, _id!),
    );
  }

  Widget _detalle(Textos textos, String id) {
    final estilos = Theme.of(context).textTheme;
    final suyos = widget.datos.deProducto(id);
    final losTiene = {for (final p in suyos) p.proveedorId};
    final otros = [
      for (final p in widget.datos.proveedores)
        if (!losTiene.contains(p.id)) p,
    ];
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                nombreDelProducto(textos, widget.caja, id),
                style: estilos.titleMedium,
              ),
              MinimoDelProducto(
                key: ValueKey(id),
                caja: widget.caja,
                productoId: id,
              ),
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Text(textos.ultimoPrecioAyuda, style: estilos.bodyMedium),
        ),
        const Divider(),
        if (suyos.isEmpty) Vacio(textos.sinProveedor),
        for (final p in suyos) ...[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(
                        widget.datos.proveedor(p.proveedorId).nombre,
                        style: estilos.titleSmall,
                      ),
                      if (p.habitual)
                        Text(
                          textos.habitual,
                          style: estilos.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.tertiary,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: () => widget.cambiar(
                            () => _inventario.ponerHabitual(
                              widget.datos,
                              id,
                              p.proveedorId,
                            ),
                          ),
                          child: Text(textos.hacerHabitual),
                        ),
                      CodigoEditable(
                        caja: widget.caja,
                        cosa: cosaDeLaTienda(id),
                        proveedorId: p.proveedorId,
                      ),
                    ],
                  ),
                ),
                UltimoPrecio(p),
              ],
            ),
          ),
          const Divider(),
        ],
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              if (otros.isNotEmpty) ...[
                Text(textos.agregarProveedor, style: estilos.titleSmall),
                Opciones(
                  opciones: [for (final p in otros) (p.id, p.nombre)],
                  alElegir: (proveedorId) => widget.cambiar(
                    () => _inventario.agregarProveedor(
                      widget.datos,
                      id,
                      proveedorId,
                    ),
                  ),
                ),
              ],
              if (widget.datos.proveedores.isEmpty)
                Text(textos.proveedoresVacio, style: estilos.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}
