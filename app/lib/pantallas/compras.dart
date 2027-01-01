import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../textos/textos.dart';
import 'errores.dart';
import 'lista_de_compras.dart';
import 'llego_viaje.dart';
import 'piezas.dart';
import 'productos_y_proveedores.dart';
import 'proveedores.dart';
import 'revision_de_precios.dart';
import 'viajes_anteriores.dart';

enum _Paso { comprar, revisar, llego, anteriores, proveedores, productos }

/// Hace un cambio y pone en pantalla cómo quedó; falso si no se pudo, y ya lo dijo.
typedef Cambiar = Future<bool> Function(
  Future<DatosDeCompras> Function() cambio,
);

/// Solo el Dueño, con Compras encendida.
class Compras extends StatefulWidget {
  const Compras({super.key, required this.caja, required this.alLlegar});

  final Caja caja;

  /// Se recibió el Viaje.
  final VoidCallback alLlegar;

  @override
  State<Compras> createState() => _ComprasState();
}

class _ComprasState extends State<Compras> {
  _Paso _paso = _Paso.comprar;
  bool _guardando = false;
  late Future<DatosDeCompras> _datos = _pedir();

  @override
  void initState() {
    super.initState();
    widget.caja.sincronizar().ignore();
  }

  Future<DatosDeCompras> _pedir() =>
      widget.caja.inventario.compras()..ignore(); // lo muestra Cargado

  void _cargar() => setState(() {
    _datos = _pedir();
  });

  /// Hace un cambio de Proveedores. Mientras tanto no se toca nada, para no perder lo que se escriba.
  Future<bool> _cambiar(Future<DatosDeCompras> Function() cambio) async {
    setState(() => _guardando = true);
    try {
      final datos = await cambio();
      if (!mounted) return false;
      setState(() {
        _datos = SynchronousFuture(datos);
      });
      widget.caja.sincronizar().ignore(); // la lista usa estos datos
      return true;
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
      return false;
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Bloqueable(
      bloqueado: _guardando,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Opciones(
              opciones: [
                (_Paso.comprar, textos.comprar),
                (_Paso.revisar, _revisar(textos)),
                (_Paso.llego, textos.llego),
                (_Paso.anteriores, textos.viajesAnteriores),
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
              _Paso.comprar => ListaDeCompras(caja: widget.caja),
              _Paso.revisar => RevisionDePrecios(caja: widget.caja),
              _Paso.llego => LlegoViaje(
                caja: widget.caja,
                alLlegar: widget.alLlegar,
              ),
              _Paso.anteriores => ViajesAnteriores(caja: widget.caja),
              _Paso.proveedores => _conDatos(
                (datos) => Proveedores(
                  caja: widget.caja,
                  datos: datos,
                  cambiar: _cambiar,
                ),
              ),
              _Paso.productos => _conDatos(
                (datos) => ProductosYProveedores(
                  caja: widget.caja,
                  datos: datos,
                  cambiar: _cambiar,
                ),
              ),
            },
          ),
        ],
      ),
    );
  }

  String _revisar(Textos textos) {
    final faltan = preciosQueFaltan(widget.caja.compras.cosas);
    return faltan == 0
        ? textos.revisarPrecios
        : textos.revisarPreciosFaltan(faltan);
  }

  Widget _conDatos(Widget Function(DatosDeCompras) construir) =>
      Cargado(futuro: _datos, reintentar: _cargar, construir: construir);
}
