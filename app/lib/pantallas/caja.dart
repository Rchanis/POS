import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../catalogo/producto.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// La pantalla de caja: Productos con buscador por nombre. Funciona sin conexión con lo último que bajó.
class PantallaCaja extends StatefulWidget {
  const PantallaCaja({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<PantallaCaja> createState() => _PantallaCajaState();
}

class _PantallaCajaState extends State<PantallaCaja> {
  List<Producto> _productos = const [];
  String _busqueda = '';
  bool _conectado = true;

  @override
  void initState() {
    super.initState();
    _cargar();
    _sincronizar();
  }

  Future<void> _sincronizar() async {
    final resultado = await widget.motor.sincronizar();
    if (!mounted) return;
    setState(() => _conectado = resultado.conectado);
    await _cargar();
  }

  Future<void> _cargar() async {
    final productos = _busqueda.isEmpty ? await widget.motor.productos() : await widget.motor.buscar(_busqueda);
    if (mounted) setState(() => _productos = productos);
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.vender)),
      body: Column(children: [
        if (!_conectado) MaterialBanner(content: Text(t.sinConexionAviso), actions: [
          TextButton(onPressed: _sincronizar, child: Text(t.reintentar)),
        ]),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t.buscarProducto),
            onChanged: (texto) {
              _busqueda = texto;
              _cargar();
            },
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final p in _productos)
              ListTile(
                title: Text(p.nombre),
                trailing: p.precio == null ? null : Text(formatoQuetzales(p.precio!)),
              ),
          ]),
        ),
      ]),
    );
  }
}
