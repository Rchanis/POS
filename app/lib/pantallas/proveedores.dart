import 'package:material_ui/material_ui.dart';

import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../caja/id.dart';
import '../caja/inventario.dart';
import '../caja/precio_confirmado.dart';
import '../textos/textos.dart';
import 'compras.dart';
import 'con_panel.dart';
import 'confirmar_precio.dart';
import 'piezas.dart';

/// A quién se le compra, con sus datos y su último precio en cada Producto.
class Proveedores extends StatefulWidget {
  const Proveedores({
    super.key,
    required this.caja,
    required this.datos,
    required this.cambiar,
  });

  final Caja caja;
  final DatosDeCompras datos;
  final Cambiar cambiar;

  @override
  State<Proveedores> createState() => _ProveedoresState();
}

class _ProveedoresState extends State<Proveedores> {
  String? _id;
  String _nombre = '';
  String _telefono = '';
  String _nota = '';
  String _busqueda = '';

  /// La que tenía al abrirlo.
  String _busquedaGuardada = '';

  /// Uno nuevo lleva su id desde que se empieza, para que reintentar no lo duplique.
  void _abrir(Proveedor proveedor) => setState(() {
    _id = proveedor.id;
    _nombre = proveedor.nombre;
    _telefono = proveedor.telefono;
    _nota = proveedor.nota;
    _busqueda = _busquedaGuardada = proveedor.busqueda ?? '';
  });

  Future<void> _guardar() async {
    final proveedor = Proveedor(
      id: _id!,
      nombre: _nombre,
      telefono: _telefono,
      nota: _nota,
      busqueda: _busqueda.trim() == _busquedaGuardada ? null : _busqueda.trim(),
    );
    final guardado = await widget.cambiar(
      () => widget.caja.inventario.guardarProveedor(widget.datos, proveedor),
    );
    if (!guardado || !mounted) return;
    avisar(context, Textos.of(context).proveedorGuardado);
    setState(() => _id = null);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PantallaConPanel(
      panelAbierto: _id != null,
      alVolver: () => setState(() => _id = null),
      contenido: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => _abrir(Proveedor(id: nuevoId(), nombre: '')),
                style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
                child: Text(textos.nuevoProveedor),
              ),
            ),
          ),
          const Divider(),
          if (widget.datos.proveedores.isEmpty) Vacio(textos.proveedoresVacio),
          for (final proveedor in widget.datos.proveedores)
            Fila(
              titulo: proveedor.nombre,
              detalle: [
                proveedor.telefono,
                proveedor.nota,
              ].where((t) => t != '').join(' · '),
              elegida: proveedor.id == _id,
              alTocar: () => _abrir(proveedor),
            ),
        ],
      ),
      panel: _id == null
          ? Vacio(textos.proveedoresPanelVacio)
          : _formulario(textos, _id!),
    );
  }

  Widget _formulario(Textos textos, String id) {
    final estilos = Theme.of(context).textTheme;
    final conBusqueda = widget.caja.codigos.seVen;
    final busqueda = _busqueda.trim();
    final busquedaBien =
        !conBusqueda || busqueda.isEmpty || busquedaValida(busqueda);
    final yaEsta = widget.datos.proveedores.any((p) => p.id == id);
    final suyos = [
      for (final p in widget.datos.deProductos)
        if (p.proveedorId == id) p,
    ];
    return ListView(
      key: ValueKey(id),
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (!yaEsta)
                Text(textos.nuevoProveedor, style: estilos.titleMedium),
              Campo(
                etiqueta: textos.nombre,
                inicial: _nombre,
                alCambiar: (texto) => setState(() => _nombre = texto),
              ),
              if (!yaEsta)
                Text(textos.nombreProveedorAyuda, style: estilos.bodyMedium),
              Campo(
                etiqueta: textos.telefonoOpcional,
                inicial: _telefono,
                alCambiar: (texto) => _telefono = texto,
              ),
              Campo(
                etiqueta: textos.notaOpcional,
                inicial: _nota,
                alCambiar: (texto) => _nota = texto,
              ),
              if (conBusqueda)
                CampoDeBusqueda(
                  nombre: _nombre,
                  inicial: _busqueda,
                  alCambiar: (texto) => setState(() => _busqueda = texto),
                ),
              BotonDePie(
                texto: textos.guardar,
                alTocar: _nombre.trim() == '' || !busquedaBien
                    ? null
                    : _guardar,
              ),
            ],
          ),
        ),
        if (yaEsta) ...[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              textos.productosDelProveedor,
              style: estilos.titleSmall,
            ),
          ),
          const Divider(),
          if (suyos.isEmpty) Vacio(textos.productosDelProveedorVacio),
          for (final p in suyos)
            Fila(
              titulo: nombreDelProducto(textos, widget.caja, p.productoId),
              derecha: UltimoPrecio(p),
            ),
        ],
      ],
    );
  }
}
