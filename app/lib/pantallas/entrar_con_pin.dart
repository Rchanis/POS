import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// La Caja esperando PIN: cada Usuario elige su nombre y escribe su PIN de 4 dígitos.
class EntrarConPin extends StatefulWidget {
  const EntrarConPin({super.key, required this.motor, required this.alEntrar});

  final MotorCaja motor;
  final VoidCallback alEntrar;

  @override
  State<EntrarConPin> createState() => _EntrarConPinState();
}

class _EntrarConPinState extends State<EntrarConPin> {
  List<UsuarioCaja>? _usuarios;
  UsuarioCaja? _elegido;
  String _pin = '';
  String? _mensaje;
  bool _verificando = false;

  @override
  void initState() {
    super.initState();
    widget.motor.usuariosDeLaCaja().then((u) {
      if (mounted) setState(() => _usuarios = u);
    });
  }

  Future<void> _digito(String d) async {
    if (_verificando || _pin.length >= 4) return;
    setState(() => _pin += d);
    if (_pin.length < 4) return;
    final t = Textos.of(context);
    setState(() => _verificando = true);
    try {
      await widget.motor.entrar(_elegido!.id, _pin);
      widget.alEntrar();
      return;
    } on PinIncorrecto catch (e) {
      _mensaje = t.pinIncorrecto(e.intentosRestantes);
    } on UsuarioBloqueado catch (e) {
      _mensaje = t.usuarioBloqueado(formatoHora(e.hasta));
    } on PrimerInicioPideInternet {
      _mensaje = t.primerInicioPideInternet;
    } catch (e) {
      _mensaje = mensajeDeError(t, e);
    }
    if (mounted) {
      setState(() {
        _pin = '';
        _verificando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final usuarios = _usuarios;
    if (usuarios == null) return const Center(child: CircularProgressIndicator());
    final elegido = _elegido;
    if (elegido == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t.quienEres, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: [
              for (final u in usuarios)
                FilledButton.tonal(
                  onPressed: () => setState(() {
                    _elegido = u;
                    _mensaje = null;
                  }),
                  child: Padding(padding: const EdgeInsets.all(12), child: Text(u.nombre)),
                ),
            ]),
          ]),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(elegido.nombre, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(i < _pin.length ? Icons.circle : Icons.circle_outlined, size: 18),
                ),
            ]),
            if (_mensaje != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_mensaje!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.6,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9'])
                  OutlinedButton(onPressed: () => _digito(d), child: Text(d, style: const TextStyle(fontSize: 22))),
                TextButton(onPressed: () => setState(() => _elegido = null), child: Text(t.otro)),
                OutlinedButton(onPressed: () => _digito('0'), child: const Text('0', style: TextStyle(fontSize: 22))),
                IconButton(
                  onPressed: _pin.isEmpty ? null : () => setState(() => _pin = _pin.substring(0, _pin.length - 1)),
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

/// "Cambiar mi PIN": pide el actual y el nuevo. Pide conexión.
class DialogoCambiarPin extends StatefulWidget {
  const DialogoCambiarPin({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoCambiarPin> createState() => _DialogoCambiarPinState();
}

class _DialogoCambiarPinState extends State<DialogoCambiarPin> {
  final _actual = TextEditingController();
  final _nuevo = TextEditingController();
  String? _error;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    try {
      await widget.motor.cambiarPin(_actual.text, _nuevo.text);
      if (mounted) Navigator.pop(context, true);
    } on PinInvalido {
      setState(() => _error = t.pinDeCuatroDigitos);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    InputDecoration campo(String etiqueta) => InputDecoration(labelText: etiqueta, counterText: '');
    return AlertDialog(
      title: Text(t.cambiarMiPin),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _actual, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, decoration: campo(t.pinActual)),
        TextField(controller: _nuevo, obscureText: true, maxLength: 4, keyboardType: TextInputType.number, decoration: campo(t.pinNuevo)),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardar, child: Text(t.guardar)),
      ],
    );
  }
}
