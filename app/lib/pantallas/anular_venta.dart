import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'para_facturar.dart';
import 'autorizacion.dart';
import 'productos.dart';

/// Anular la Venta entera: motivo y Autorización del Dueño, con conexión. Devuelve la Venta anulada.
Future<Venta?> anularVenta(BuildContext context, MotorCaja motor, Venta venta) =>
    showDialog<Venta>(context: context, builder: (_) => _DialogoAnular(motor: motor, venta: venta));

class _DialogoAnular extends StatefulWidget {
  const _DialogoAnular({required this.motor, required this.venta});

  final MotorCaja motor;
  final Venta venta;

  @override
  State<_DialogoAnular> createState() => _DialogoAnularState();
}

class _DialogoAnularState extends State<_DialogoAnular> {
  final _motivo = TextEditingController();
  String? _error;
  bool _anulando = false;

  Future<void> _anular() async {
    final t = Textos.of(context);
    if (_motivo.text.trim().isEmpty) {
      setState(() => _error = t.faltaMotivo);
      return;
    }
    final autorizacion = await pedirAutorizacion(context, widget.motor, accion: t.anularVenta);
    if (autorizacion == null || !mounted) return;
    setState(() => _anulando = true);
    try {
      final anulada = await widget.motor.anular(widget.venta, _motivo.text, autorizacion);
      if (anulada.pendienteFel case final pendiente? when mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(t.avisoVentaFacturada(textoPendienteFel(t, pendiente))),
            actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(t.listo))],
          ),
        );
      }
      if (mounted) Navigator.pop(context, anulada);
    } on SinConexion {
      setState(() => _error = t.anularPideConexion);
    } on ErrorApi catch (e) {
      setState(() => _error = e.estado == 404 ? t.ventaSinSubir : mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _anulando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text('${t.anularVenta} ${widget.venta.numero}'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${formatoQuetzales(widget.venta.total)} · ${t.anularTodoRegresa}'),
          const SizedBox(height: 8),
          TextField(
            controller: _motivo,
            autofocus: true,
            decoration: InputDecoration(labelText: t.motivo),
            onChanged: (_) => setState(() => _error = null),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _anulando ? null : _anular, child: Text(t.anularVenta)),
      ],
    );
  }
}
