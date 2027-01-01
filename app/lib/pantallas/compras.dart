import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'errores.dart';
import 'piezas.dart';
import 'productos_y_proveedores.dart';
import 'proveedores.dart';

enum _Paso { comprar, proveedores, productos }

/// Solo el Dueño, con Compras encendida.
class Compras extends StatefulWidget {
  const Compras({super.key, required this.caja});

  final Caja caja;

  @override
  State<Compras> createState() => _ComprasState();
}

class _ComprasState extends State<Compras> {
  _Paso _paso = _Paso.comprar;
  late Future<DatosDeCompras> _datos = _pedir();

  Future<DatosDeCompras> _pedir() =>
      widget.caja.inventario.compras()..ignore(); // lo muestra Cargado

  void _cargar() => setState(() {
    _datos = _pedir();
  });

  void _poner(DatosDeCompras datos) => setState(() {
    _datos = SynchronousFuture(datos);
  });

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Opciones(
            opciones: [
              (_Paso.comprar, textos.comprar),
              (_Paso.proveedores, textos.proveedores),
              (_Paso.productos, textos.productos),
            ],
            elegida: _paso,
            alElegir: (paso) => setState(() => _paso = paso),
          ),
        ),
        const Divider(),
        Expanded(
          child: switch (_paso) {
            _Paso.comprar => PantallaConPanel(
              contenido: Vacio(textos.comprasVacio),
              panel: Vacio(textos.comprasPanelVacio),
            ),
            _Paso.proveedores => _conDatos(
              (datos) => Proveedores(
                caja: widget.caja,
                datos: datos,
                alCambiar: _poner,
              ),
            ),
            _Paso.productos => _conDatos(
              (datos) => ProductosYProveedores(
                caja: widget.caja,
                datos: datos,
                alCambiar: _poner,
              ),
            ),
          },
        ),
      ],
    );
  }

  Widget _conDatos(Widget Function(DatosDeCompras) construir) =>
      Cargado(futuro: _datos, reintentar: _cargar, construir: construir);
}
