import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../aplicacion.dart';
import '../l10n/textos.dart';

/// El Dueño entra con correo y contraseña.
class PantallaEntrar extends StatefulWidget {
  const PantallaEntrar({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  @override
  State<PantallaEntrar> createState() => _PantallaEntrarState();
}

class _PantallaEntrarState extends State<PantallaEntrar> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  String? _error;
  bool _enviando = false;

  Future<void> _entrar() async {
    final t = Textos.of(context);
    if (_correo.text.trim().isEmpty || _contrasena.text.isEmpty) {
      setState(() => _error = t.faltaCorreoOContrasena);
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await widget.aplicacion.iniciarSesion(_correo.text, _contrasena.text);
    } on SinConexion {
      setState(() => _error = t.necesitaInternet);
    } on ErrorApi catch (e) {
      setState(() => _error = e.codigo == 'credenciales_invalidas' ? t.credencialesInvalidas : t.errorInesperado(e.mensaje));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.entrarTitulo, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _correo,
                    decoration: InputDecoration(labelText: t.correo),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _contrasena,
                    decoration: InputDecoration(labelText: t.contrasena),
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _entrar(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _enviando ? null : _entrar, child: Text(t.entrar)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
