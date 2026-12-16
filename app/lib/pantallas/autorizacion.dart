import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// Autorización del Dueño para una acción reservada. Si quien usa la Caja es Dueño, no pide nada;
/// si no, pide el PIN de un Dueño sin cambiar de Usuario. null si se cancela.
Future<Autorizacion?> pedirAutorizacion(BuildContext context, MotorCaja motor, {required String accion}) async {
  if (motor.autorizacionPropia case final propia?) return propia;
  return showDialog<Autorizacion>(context: context, builder: (_) => _DialogoAutorizacion(motor: motor, accion: accion));
}

class _DialogoAutorizacion extends StatefulWidget {
  const _DialogoAutorizacion({required this.motor, required this.accion});

  final MotorCaja motor;
  final String accion;

  @override
  State<_DialogoAutorizacion> createState() => _DialogoAutorizacionState();
}

class _DialogoAutorizacionState extends State<_DialogoAutorizacion> {
  final _pin = TextEditingController();
  String? _error;

  Future<void> _autorizar() async {
    final t = Textos.of(context);
    try {
      final autorizacion = await widget.motor.autorizar(_pin.text);
      if (mounted) Navigator.pop(context, autorizacion);
    } on PinIncorrecto catch (e) {
      setState(() => _error = t.pinIncorrecto(e.intentosRestantes));
    } on UsuarioBloqueado catch (e) {
      setState(() => _error = t.usuarioBloqueado(formatoHora(e.hasta)));
    }
    _pin.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(t.autorizacionDelDueno),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.accion),
        TextField(
          controller: _pin,
          autofocus: true,
          obscureText: true,
          maxLength: 4,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: t.pinDelDueno, counterText: '', errorText: _error),
          onSubmitted: (_) => _autorizar(),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _autorizar, child: Text(t.autorizar)),
      ],
    );
  }
}
