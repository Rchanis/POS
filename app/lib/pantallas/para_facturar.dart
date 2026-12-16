import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../l10n/textos.dart';
import '../formato.dart';
import 'productos.dart';

/// El aviso al anular o devolver una Venta ya facturada: qué hay que hacer en el facturador.
String textoPendienteFel(Textos t, String tipo) => switch (tipo) {
      'anularFel' => t.pendienteAnularFel,
      'notaCredito' => t.pendienteNotaCredito,
      _ => t.pendienteCorregirFacturaDiaria,
    };

/// "Para facturar": lo que el Dueño todavía tiene que certificar como FEL fuera del POS, y los pendientes de
/// Ventas facturadas que anuló o devolvió. Solo el Dueño, con conexión.
class PantallaParaFacturar extends StatefulWidget {
  const PantallaParaFacturar({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaParaFacturar> createState() => _PantallaParaFacturarState();
}

class _PantallaParaFacturarState extends State<PantallaParaFacturar> {
  late Future<Map<String, Object?>> _datos = _cargar();

  Future<Map<String, Object?>> _cargar() async => await widget.api.get('/para-facturar') as Map<String, Object?>;

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
      setState(() => _datos = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  /// Pide el número de FEL (opcional) y marca.
  Future<void> _marcar(String titulo, String ruta) async {
    final t = Textos.of(context);
    final numero = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: TextField(controller: numero, decoration: InputDecoration(labelText: t.numeroFelOpcional)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.marcarFacturada)),
        ],
      ),
    );
    if (ok == true) await _intentar(() => widget.api.post(ruta, {'numeroFel': numero.text.trim().isEmpty ? null : numero.text.trim()}));
  }

  static Dinero _q(Object? v) => Dinero.deQuetzales(v as num? ?? 0);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.paraFacturar)),
      body: FutureBuilder(
        future: _datos,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
          final datos = snap.data;
          if (datos == null) return const Center(child: CircularProgressIndicator());
          final plazo = datos['plazoDias'] as int;
          final dias = (datos['dias'] as List<Object?>).cast<Map<String, Object?>>();
          final pendientes = (datos['pendientesFel'] as List<Object?>).cast<Map<String, Object?>>();
          if (dias.isEmpty && pendientes.isEmpty) return Center(child: Text(t.nadaParaFacturar));
          return ListView(padding: const EdgeInsets.all(8), children: [
            if (pendientes.isNotEmpty) ...[
              ListTile(title: Text(t.pendientesDeFel, style: tema.textTheme.titleMedium)),
              for (final p in pendientes)
                ListTile(
                  leading: Icon(Icons.warning_amber, color: tema.colorScheme.error),
                  title: Text('${p['ventaNumero']} · ${textoPendienteFel(t, p['tipo'] as String)}'),
                  subtitle: p['numeroFel'] == null ? null : Text('${t.fel} ${p['numeroFel']}'),
                  trailing: TextButton(
                    onPressed: () => _intentar(() => widget.api.post('/para-facturar/pendientes/${p['id']}/hecho', const <String, Object?>{})),
                    child: Text(t.hecho),
                  ),
                ),
              const Divider(),
            ],
            for (final d in dias)
              Card(
                color: d['vencido'] == true ? tema.colorScheme.errorContainer : null,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    title: Text(d['fecha'] as String, style: tema.textTheme.titleMedium),
                    subtitle: Text('${t.diasPendiente(d['diasPendiente'] as int, plazo)} · '
                        '${t.total} ${formatoQuetzales(_q(d['total']))} · ${t.gravable} ${formatoQuetzales(_q(d['gravable']))} · '
                        '${t.iva} ${formatoQuetzales(_q(d['iva']))}'),
                  ),
                  if (d['facturaDiaria'] case final Map<String, Object?> diaria)
                    ListTile(
                      leading: const Icon(Icons.receipt_long),
                      title: Text(t.facturaDiaria(formatoQuetzales(_q(diaria['total'])), diaria['cantidad'] as int)),
                      trailing: TextButton(
                        onPressed: () => _marcar(t.facturaDiariaDel(d['fecha'] as String), '/para-facturar/diaria/${d['fecha']}/facturada'),
                        child: Text(t.marcarFacturada),
                      ),
                    ),
                  for (final v in (d['ventas'] as List<Object?>).cast<Map<String, Object?>>())
                    ListTile(
                      dense: true,
                      title: Text('${v['numero']} · ${formatoQuetzales(_q(v['total']))}'),
                      subtitle: Text(_receptor(t, v['receptor'] as Map<String, Object?>)),
                      trailing: TextButton(
                        onPressed: () => _marcar(t.ventaNumero(v['numero'] as String), '/para-facturar/ventas/${v['id']}/facturada'),
                        child: Text(t.marcarFacturada),
                      ),
                    ),
                ]),
              ),
          ]);
        },
      ),
    );
  }

  String _receptor(Textos t, Map<String, Object?> r) =>
      r['tipo'] == 'CF' ? t.consumidorFinal : '${r['tipo']} ${r['documento']}${r['nombre'] == null ? '' : ' · ${r['nombre']}'}';
}
