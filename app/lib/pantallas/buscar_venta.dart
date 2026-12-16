import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Una Venta de otro Turno o de otra Caja, por su número (o escaneando el código del Ticket). Pide conexión.
/// El Cajero la ve sin Costo: la API no se lo manda.
class DialogoBuscarVenta extends StatefulWidget {
  const DialogoBuscarVenta({super.key, required this.api});

  final ApiPos api;

  @override
  State<DialogoBuscarVenta> createState() => _DialogoBuscarVentaState();
}

class _DialogoBuscarVentaState extends State<DialogoBuscarVenta> {
  final _numero = TextEditingController();
  Map<String, Object?>? _venta;
  String? _error;

  Future<void> _buscar() async {
    final t = Textos.of(context);
    final numero = _numero.text.trim().toUpperCase();
    if (numero.isEmpty) return;
    try {
      final venta = await widget.api.get('/ventas/numero/${Uri.encodeComponent(numero)}') as Map<String, Object?>;
      setState(() {
        _venta = venta;
        _error = null;
      });
    } catch (e) {
      setState(() {
        _venta = null;
        _error = mensajeDeError(t, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final venta = _venta;
    return AlertDialog(
      title: Text(t.buscarVentaPorNumero),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _numero,
            autofocus: true,
            decoration: InputDecoration(hintText: 'C1-0001', prefixIcon: const Icon(Icons.qr_code_scanner)),
            onSubmitted: (_) => _buscar(),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!)),
          if (venta != null) ...[
            const SizedBox(height: 12),
            Text('${venta['numero']} · ${formatoDiaYHora(DateTime.parse(venta['fechaHora'] as String))}'),
            Text('${venta['usuarioNombre']} · ${venta['estado']}'),
            const Divider(),
            for (final l in (venta['lineas'] as List<Object?>).cast<Map<String, Object?>>())
              Text('${l['cantidad']} ${l['unidad']} ${l['descripcion']} · Q${(l['total'] as num).toStringAsFixed(2)}'),
            const Divider(),
            Text('${t.total}: Q${(venta['total'] as num).toStringAsFixed(2)}', style: Theme.of(context).textTheme.titleMedium),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cerrar)),
        FilledButton(onPressed: _buscar, child: Text(t.buscar)),
      ],
    );
  }
}
