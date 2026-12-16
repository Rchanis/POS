import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../dominio/precio.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// El Dueño guarda los datos fiscales del Negocio. Pide conexión.
class PantallaDatosFiscales extends StatefulWidget {
  const PantallaDatosFiscales({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaDatosFiscales> createState() => _PantallaDatosFiscalesState();
}

class _PantallaDatosFiscalesState extends State<PantallaDatosFiscales> {
  static const _campos = ['nit', 'razonSocial', 'nombreComercial', 'establecimiento', 'direccion', 'fraseIsr'];
  final _controles = {for (final c in _campos) c: TextEditingController()};
  Regimen? _regimen;
  Regimen? _regimenGuardado;
  String? _logo;
  Object? _error;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final negocio = await widget.api.get('') as Map<String, Object?>;
      final datos = negocio['datosFiscales'] as Map<String, Object?>? ?? const {};
      for (final c in _campos) {
        _controles[c]!.text = datos[c] as String? ?? '';
      }
      _regimen = _regimenGuardado = Regimen.deCodigo(negocio['regimen'] as String);
      _logo = datos['logo'] as String?;
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _elegirLogo() async {
    final archivos = await FilePicker.pickFiles(type: FileType.image);
    if (archivos.isEmpty) return;
    final archivo = archivos.single;
    final bytes = await archivo.readAsBytes();
    setState(() => _logo = base64Encode(bytes));
  }

  Future<void> _guardar() async {
    final t = Textos.of(context);
    if (_regimen != _regimenGuardado) {
      final confirmado = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.cambiarRegimenTitulo),
          content: Text(t.cambiarRegimenAviso),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.cambiar)),
          ],
        ),
      );
      if (confirmado != true) return;
    }
    try {
      await widget.api.put('/datos-fiscales', {
        for (final c in _campos) c: _controles[c]!.text,
        'regimen': _regimen!.codigo,
        'logo': _logo,
      });
      _regimenGuardado = _regimen;
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.guardado)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final etiquetas = {
      'nit': t.nit,
      'razonSocial': t.razonSocial,
      'nombreComercial': t.nombreComercial,
      'establecimiento': t.establecimiento,
      'direccion': t.direccion,
      'fraseIsr': t.fraseIsr,
    };
    return Scaffold(
      appBar: AppBar(title: Text(t.datosFiscales)),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(mensajeDeError(t, _error!)),
                    TextButton(onPressed: _cargar, child: Text(t.reintentar)),
                  ]),
                )
              : ListView(padding: const EdgeInsets.all(16), children: [
                  for (final c in _campos)
                    TextField(controller: _controles[c], decoration: InputDecoration(labelText: etiquetas[c])),
                  const SizedBox(height: 12),
                  Text(t.regimen),
                  SegmentedButton<Regimen>(
                    segments: [
                      ButtonSegment(value: Regimen.general, label: Text(t.regimenGeneral)),
                      ButtonSegment(value: Regimen.pequenoContribuyente, label: Text(t.regimenPequeno)),
                    ],
                    selected: {?_regimen},
                    onSelectionChanged: (s) => setState(() => _regimen = s.single),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (_logo != null) Image.memory(base64Decode(_logo!), height: 48),
                    TextButton(onPressed: _elegirLogo, child: Text(t.elegirLogo)),
                    if (_logo != null) TextButton(onPressed: () => setState(() => _logo = null), child: Text(t.quitarLogo)),
                  ]),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: _guardar, child: Text(t.guardar)),
                ]),
    );
  }
}
