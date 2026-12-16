import 'package:material_ui/material_ui.dart';

import '../catalogo/inventario_remoto.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// "Existencias bajas": los Productos en o bajo su Mínimo y los negativos. Solo el Dueño, con conexión.
class PantallaExistenciasBajas extends StatelessWidget {
  const PantallaExistenciasBajas({super.key, required this.inventario});

  final InventarioRemoto inventario;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.existenciasBajas)),
      body: FutureBuilder(
        future: inventario.existenciasBajas(),
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final bajas = estado.data;
          if (bajas == null) return const Center(child: CircularProgressIndicator());
          if (bajas.isEmpty) return Center(child: Text(t.sinExistenciasBajas));
          String numero(double n) => n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
          return ListView(children: [
            for (final p in bajas)
              ListTile(
                title: Text(p.nombre),
                subtitle: p.minimo == null ? null : Text(t.minimoDe('${numero(p.minimo!)} ${p.unidad}')),
                trailing: Text(
                  '${numero(p.existencias)} ${p.unidad}',
                  style: TextStyle(color: p.existencias < 0 ? Theme.of(context).colorScheme.error : null, fontWeight: FontWeight.bold),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// Contador de Existencias bajas para el inicio del Dueño. Sin conexión no muestra nada.
class ContadorExistenciasBajas extends StatefulWidget {
  const ContadorExistenciasBajas({super.key, required this.inventario});

  final InventarioRemoto inventario;

  @override
  State<ContadorExistenciasBajas> createState() => _ContadorExistenciasBajasState();
}

class _ContadorExistenciasBajasState extends State<ContadorExistenciasBajas> {
  late final Future<int> _cuantos = widget.inventario.existenciasBajas().then((l) => l.length, onError: (_) => 0);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _cuantos,
        builder: (context, estado) => (estado.data ?? 0) == 0 ? const SizedBox.shrink() : Badge(label: Text('${estado.data}')),
      );
}
