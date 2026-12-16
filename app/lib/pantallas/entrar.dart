import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../aplicacion.dart';
import '../l10n/textos.dart';
import 'productos.dart';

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

  Future<void> _avisar(String texto) async {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  /// "¿Olvidaste tu contraseña?": manda un enlace al correo.
  Future<void> _olvideContrasena() async {
    final t = Textos.of(context);
    final correo = TextEditingController(text: _correo.text);
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.olvideContrasena),
        content: TextField(controller: correo, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t.correo)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.mandarEnlace)),
        ],
      ),
    );
    if (confirmado != true) return;
    try {
      await widget.aplicacion.recuperarContrasena(correo.text);
      await _avisar(t.enlaceMandado);
    } catch (e) {
      await _avisar(mensajeDeError(t, e));
    }
  }

  /// Un enlace del correo (contraseña nueva) o una invitación de otro Dueño, pegado aquí.
  Future<void> _tengoEnlace() async {
    final t = Textos.of(context);
    final enlace = TextEditingController();
    final nombre = TextEditingController();
    final correo = TextEditingController();
    final contrasena = TextEditingController();
    final esInvitacion = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refrescar) {
          final invitacion = enlace.text.contains('invitacion');
          return AlertDialog(
            title: Text(t.tengoUnEnlace),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: enlace, decoration: InputDecoration(labelText: t.pegaElEnlace), onChanged: (_) => refrescar(() {})),
              if (invitacion) ...[
                TextField(controller: nombre, decoration: InputDecoration(labelText: t.nombre)),
                TextField(controller: correo, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t.correo)),
              ],
              TextField(controller: contrasena, obscureText: true, decoration: InputDecoration(labelText: t.contrasenaNueva)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
              FilledButton(onPressed: () => Navigator.pop(context, invitacion), child: Text(t.guardar)),
            ],
          );
        },
      ),
    );
    if (esInvitacion == null) return;
    try {
      if (esInvitacion) {
        await widget.aplicacion.aceptarInvitacion(
            enlace: enlace.text, nombre: nombre.text, correo: correo.text, contrasena: contrasena.text);
      } else {
        await widget.aplicacion.restablecerContrasena(enlace.text, contrasena.text);
        await _avisar(t.contrasenaCambiada);
      }
    } catch (e) {
      await _avisar(mensajeDeError(t, e));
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
                  const SizedBox(height: 8),
                  TextButton(onPressed: _olvideContrasena, child: Text(t.olvideContrasena)),
                  TextButton(onPressed: _tengoEnlace, child: Text(t.tengoUnEnlace)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
