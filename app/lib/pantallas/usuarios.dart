import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_pos.dart';
import '../caja/pin.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// El Dueño crea Cajeros con nombre y PIN y pone su propio PIN. Pide conexión.
class PantallaUsuarios extends StatefulWidget {
  const PantallaUsuarios({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaUsuarios> createState() => _PantallaUsuariosState();
}

class _PantallaUsuariosState extends State<PantallaUsuarios> {
  late Future<List<Map<String, Object?>>> _usuarios = _cargar();
  bool? _altaRapidaAlVender;

  @override
  void initState() {
    super.initState();
    widget.api.get('').then((n) {
      if (mounted) setState(() => _altaRapidaAlVender = (n as Map<String, Object?>)['altaRapidaAlVender'] as bool? ?? false);
    }, onError: (_) {});
  }

  Future<List<Map<String, Object?>>> _cargar() async =>
      (await widget.api.get('/usuarios') as List<Object?>).cast<Map<String, Object?>>();

  /// Pide nombre (si [conNombre]) y PIN; devuelve null si cancela.
  Future<(String, String)?> _pedir(String titulo, {required bool conNombre}) async {
    final t = Textos.of(context);
    final nombre = TextEditingController();
    final pin = TextEditingController();
    String? error;
    return showDialog<(String, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: Text(titulo),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (conNombre) TextField(controller: nombre, autofocus: true, decoration: InputDecoration(labelText: t.nombre)),
            TextField(
              controller: pin,
              obscureText: true,
              maxLength: 4,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t.pin, counterText: '', errorText: error),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
            FilledButton(
              onPressed: () {
                if (!Pin.esValido(pin.text) || (conNombre && nombre.text.trim().isEmpty)) {
                  refrescar(() => error = t.pinDeCuatroDigitos);
                  return;
                }
                Navigator.pop(context, (nombre.text.trim(), pin.text));
              },
              child: Text(t.guardar),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
      setState(() => _usuarios = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _nuevoCajero() async {
    final datos = await _pedir(Textos.of(context).nuevoCajero, conNombre: true);
    if (datos != null) await _intentar(() => widget.api.post('/usuarios', {'nombre': datos.$1, 'pin': datos.$2}));
  }

  Future<void> _miPin() async {
    final datos = await _pedir(Textos.of(context).miPin, conNombre: false);
    if (datos != null) await _intentar(() => widget.api.put('/usuarios/yo/pin', {'pin': datos.$2}));
  }

  Future<void> _reiniciarPin(Map<String, Object?> usuario) async {
    final datos = await _pedir(Textos.of(context).reiniciarPinDe(usuario['nombre'] as String), conNombre: false);
    if (datos != null) await _intentar(() => widget.api.put('/usuarios/${usuario['id']}/pin', {'pin': datos.$2}));
  }

  /// Desactivar no borra: lo que hizo queda a su nombre. Las Cajas sin conexión se enteran al sincronizar.
  Future<void> _activar(Map<String, Object?> usuario, bool activo) =>
      _intentar(() => widget.api.put('/usuarios/${usuario['id']}/activo', {'activo': activo}));

  /// Invita a otro Dueño por correo (le llega el enlace) o por teléfono (se comparte el enlace por WhatsApp o SMS).
  Future<void> _invitarDueno() async {
    final t = Textos.of(context);
    final nombre = TextEditingController();
    final contacto = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.invitarDueno),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nombre, autofocus: true, decoration: InputDecoration(labelText: t.nombre)),
          TextField(controller: contacto, decoration: InputDecoration(labelText: t.correoOTelefono)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.invitar)),
        ],
      ),
    );
    if (ok != true) return;
    final esCorreo = contacto.text.contains('@');
    await _intentar(() async {
      final creada = await widget.api.post('/invitaciones', {
        'nombre': nombre.text.trim(),
        if (esCorreo) 'correo': contacto.text.trim() else 'telefono': contacto.text.trim(),
      }) as Map<String, Object?>;
      if (esCorreo) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.invitacionMandada)));
      } else {
        await SharePlus.instance.share(ShareParams(text: t.invitacionTexto(creada['enlace'] as String)));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.usuarios), actions: [
        TextButton(onPressed: _invitarDueno, child: Text(t.invitarDueno)),
        TextButton(onPressed: _miPin, child: Text(t.miPin)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevoCajero,
        icon: const Icon(Icons.person_add_alt),
        label: Text(t.nuevoCajero),
      ),
      body: FutureBuilder(
        future: _usuarios,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final usuarios = estado.data;
          if (usuarios == null) return const Center(child: CircularProgressIndicator());
          return ListView(children: [
            if (_altaRapidaAlVender != null)
              SwitchListTile(
                value: _altaRapidaAlVender!,
                title: Text(t.altaRapidaAlVender),
                subtitle: Text(t.altaRapidaAlVenderExplicacion),
                onChanged: (v) => _intentar(() async {
                  await widget.api.put('/ajustes', {'altaRapidaAlVender': v});
                  setState(() => _altaRapidaAlVender = v);
                }),
              ),
            for (final u in usuarios)
              ListTile(
                leading: Icon(u['rol'] == 'Dueno' ? Icons.star_outline : Icons.person_outline),
                title: Text(u['nombre'] as String),
                subtitle: Text([
                  u['titular'] == true ? t.duenoTitular : u['rol'] == 'Dueno' ? t.dueno : t.cajero,
                  if (u['tienePin'] != true) t.sinPin,
                  if (u['activo'] != true) t.desactivado,
                ].join(' · ')),
                // Al Dueño titular nadie lo desactiva; a otro Dueño sí. El PIN de un Dueño lo cambia él mismo.
                trailing: u['titular'] == true
                    ? null
                    : PopupMenuButton<String>(
                        onSelected: (opcion) => opcion == 'pin' ? _reiniciarPin(u) : _activar(u, u['activo'] != true),
                        itemBuilder: (_) => [
                          if (u['rol'] != 'Dueno') PopupMenuItem(value: 'pin', child: Text(t.reiniciarPin)),
                          PopupMenuItem(value: 'activo', child: Text(u['activo'] == true ? t.desactivar : t.activar)),
                        ],
                      ),
              ),
          ]);
        },
      ),
    );
  }
}
