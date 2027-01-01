import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'errores.dart';
import 'piezas.dart';

/// Dónde se compra cada Producto: su Proveedor habitual y el último precio en cada uno.
class ProductosYProveedores extends StatefulWidget {
  const ProductosYProveedores({
    super.key,
    required this.caja,
    required this.datos,
    required this.alCambiar,
  });

  final Caja caja;
  final DatosDeCompras datos;
  final ValueChanged<DatosDeCompras> alCambiar;

  @override
  State<ProductosYProveedores> createState() => _ProductosYProveedoresState();
}

class _ProductosYProveedoresState extends State<ProductosYProveedores> {
  String? _id;
  bool _guardando = false;

  Inventario get _inventario => widget.caja.inventario;

  Future<void> _cambiar(Future<DatosDeCompras> Function() cambio) async {
    setState(() => _guardando = true);
    try {
      final datos = await cambio();
      if (mounted) widget.alCambiar(datos);
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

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
                  detalle: habitual == null
                      ? textos.sinProveedor
                      : widget.datos.proveedor(habitual.proveedorId).nombre,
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
              Text(textos.ultimoPrecioAyuda, style: estilos.bodyMedium),
            ],
          ),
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
                          onPressed: _guardando
                              ? null
                              : () => _cambiar(
                                  () => _inventario.ponerHabitual(
                                    id,
                                    p.proveedorId,
                                  ),
                                ),
                          child: Text(textos.hacerHabitual),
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
                  alElegir: (proveedorId) {
                    if (_guardando) return;
                    _cambiar(
                      () => _inventario.agregarProveedor(id, proveedorId),
                    );
                  },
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
