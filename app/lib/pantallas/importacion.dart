import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../catalogo/catalogo_remoto.dart';
import '../catalogo/importacion.dart';
import '../documentos/compartir.dart';
import '../dominio/medidas.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Importación de catálogo desde .xlsx o .csv: plantilla, vista previa obligatoria, una pregunta por cada palabra de
/// unidad desconocida y qué hacer con los que ya existen.
class PantallaImportacion extends StatefulWidget {
  const PantallaImportacion({super.key, required this.catalogo});

  final CatalogoRemoto catalogo;

  @override
  State<PantallaImportacion> createState() => _PantallaImportacionState();
}

class _PantallaImportacionState extends State<PantallaImportacion> {
  late final _importacion = ImportacionRemota(widget.catalogo.api);
  late final Future<List<Unidad>> _unidades = widget.catalogo.unidadesPropias().then((propias) => [...Unidades.predefinidas, ...propias]);
  List<int>? _archivo;
  String _nombre = '';
  final Map<String, String> _palabras = {};
  VistaPreviaImportacion? _vista;
  bool _actualizar = false;
  bool _ocupado = false;
  String? _resultado;

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    setState(() => _ocupado = true);
    try {
      await accion();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _elegirArchivo() async {
    final archivos = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'csv']);
    if (archivos.isEmpty) return;
    final archivo = archivos.single;
    final bytes = await archivo.readAsBytes();
    setState(() {
      _archivo = bytes;
      _nombre = archivo.name;
      _palabras.clear();
      _resultado = null;
    });
    await _previa();
  }

  Future<void> _previa() => _intentar(() async {
        final vista = await _importacion.vistaPrevia(_archivo!, _nombre, _palabras);
        setState(() => _vista = vista);
      });

  Future<void> _importar() => _intentar(() async {
        final t = Textos.of(context);
        final r = await _importacion.importar(_archivo!, _nombre, _palabras, actualizar: _actualizar);
        setState(() {
          _resultado = t.resultadoImportacion(r.creados, r.actualizados, r.saltados + r.sinCambios, r.conError);
          _vista = null;
          _archivo = null;
        });
      });

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    final vista = _vista;
    return Scaffold(
      appBar: AppBar(title: Text(t.importarCatalogo)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(t.importarAyuda),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.download),
            label: Text(t.descargarPlantilla),
            onPressed: _ocupado ? null : () => _intentar(() async => Compartir.archivo(await _importacion.plantilla(), 'Plantilla de catálogo.xlsx')),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.upload_file),
            label: Text(t.elegirArchivo),
            onPressed: _ocupado ? null : _elegirArchivo,
          ),
        ]),
        if (_ocupado) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
        if (_resultado case final resultado?) Padding(padding: const EdgeInsets.all(12), child: Text(resultado, style: tema.textTheme.titleMedium)),
        if (vista != null) ...[
          const Divider(),
          Text(_nombre, style: tema.textTheme.titleSmall),
          Text(t.vistaPreviaResumen(vista.nuevos, vista.yaExisten, vista.errores.length)),
          for (final palabra in vista.palabrasDesconocidas)
            FutureBuilder(
              future: _unidades,
              builder: (context, snap) => ListTile(
                title: Text(t.unidadDesconocida(palabra)),
                trailing: DropdownButton<String>(
                  hint: Text(t.elegir),
                  value: _palabras[palabra],
                  items: [
                    DropdownMenuItem(value: ImportacionRemota.crearUnidad, child: Text(t.crearUnidadPropia)),
                    for (final u in snap.data ?? const <Unidad>[]) DropdownMenuItem(value: u.codigo, child: Text('${u.nombre} (${u.codigo})')),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    _palabras[palabra] = v;
                    _previa();
                  },
                ),
              ),
            ),
          if (vista.yaExisten > 0)
            SwitchListTile(
              title: Text(t.actualizarLosQueYaExisten),
              subtitle: Text(_actualizar ? t.actualizarAyuda : t.saltarAyuda),
              value: _actualizar,
              onChanged: (v) => setState(() => _actualizar = v),
            ),
          if (vista.errores.isNotEmpty) ...[
            ListTile(
              title: Text(t.filasConError(vista.errores.length), style: TextStyle(color: tema.colorScheme.error)),
              trailing: TextButton(
                onPressed: () => _intentar(() async =>
                    Compartir.archivo(await _importacion.filasConError(_archivo!, _nombre, _palabras), 'Filas con error.xlsx')),
                child: Text(t.descargarExcel),
              ),
            ),
            for (final e in vista.errores.take(50))
              ListTile(dense: true, leading: Text('${e.fila}'), title: Text(e.motivo)),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _ocupado || vista.palabrasDesconocidas.isNotEmpty || vista.nuevos + vista.yaExisten == 0 ? null : _importar,
            child: Text(t.importarBuenas(vista.nuevos + (_actualizar ? vista.yaExisten : 0))),
          ),
        ],
      ]),
    );
  }
}
