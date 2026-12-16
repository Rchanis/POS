import 'package:material_ui/material_ui.dart';

import '../aplicacion.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Los dispositivos del Negocio con su última sincronización y último Ticket. El Dueño da de baja uno perdido, lo
/// reemplaza en este dispositivo y hace el Corte forzado del Turno que quedó abierto. Pide conexión.
class PantallaDispositivos extends StatefulWidget {
  const PantallaDispositivos({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  @override
  State<PantallaDispositivos> createState() => _PantallaDispositivosState();
}

class _PantallaDispositivosState extends State<PantallaDispositivos> {
  late Future<(List<Map<String, Object?>>, List<Map<String, Object?>>)> _datos = _cargar();

  Future<(List<Map<String, Object?>>, List<Map<String, Object?>>)> _cargar() async => (
        (await widget.aplicacion.api.get('/dispositivos') as List<Object?>).cast<Map<String, Object?>>(),
        (await widget.aplicacion.api.get('/turnos/abiertos') as List<Object?>).cast<Map<String, Object?>>(),
      );

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
      if (mounted) setState(() => _datos = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<bool> _confirmar(String texto, String accion) async {
    final t = Textos.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(texto),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(accion)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _darDeBaja(Map<String, Object?> d) async {
    final t = Textos.of(context);
    if (await _confirmar(t.darDeBajaPregunta(d['nombre'] as String), t.darDeBaja)) {
      await _intentar(() => widget.aplicacion.api.post('/dispositivos/${d['id']}/baja', const <String, Object?>{}));
    }
  }

  Future<void> _reemplazar(Map<String, Object?> d) async {
    final t = Textos.of(context);
    if (!await _confirmar(t.reemplazarCajaPregunta(d['nombre'] as String), t.reemplazarCaja)) return;
    await _intentar(() => widget.aplicacion.reemplazarCaja(d['id'] as String));
    if (mounted && widget.aplicacion.dispositivo != null) Navigator.of(context).pop();
  }

  Future<void> _corteForzado(Map<String, Object?> turno) async {
    final t = Textos.of(context);
    final contado = TextEditingController();
    final nota = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.corteForzado),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t.corteForzadoAyuda),
          TextField(
            controller: contado,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t.loQueQuedoEnLaGaveta, prefixText: 'Q'),
          ),
          TextField(controller: nota, decoration: InputDecoration(labelText: t.nota)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.hacerCorte)),
        ],
      ),
    );
    final monto = Dinero.leer(contado.text);
    if (ok != true || monto == null) return;
    await _intentar(() => widget.aplicacion.api.post('/turnos/${turno['id']}/corte-forzado', {
          'contado': monto.quetzales,
          if (nota.text.trim().isNotEmpty) 'nota': nota.text.trim(),
        }));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    final esteId = widget.aplicacion.dispositivo?.id;
    return Scaffold(
      appBar: AppBar(title: Text(t.dispositivos)),
      body: FutureBuilder(
        future: _datos,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
          final datos = snap.data;
          if (datos == null) return const Center(child: CircularProgressIndicator());
          final (dispositivos, abiertos) = datos;
          return ListView(children: [
            for (final d in dispositivos)
              Card(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    leading: Icon(d['tipo'] == 'Caja' ? Icons.point_of_sale : Icons.phone_android),
                    title: Text([
                      d['nombre'] as String,
                      if (d['serie'] case final String serie) serie,
                      if (d['id'] == esteId) t.esteDispositivoCorto,
                    ].join(' · ')),
                    subtitle: Text([
                      d['ultimaSincronizacion'] == null
                          ? t.nuncaSincronizado
                          : t.sincronizadoEl(formatoDiaYHora(DateTime.parse(d['ultimaSincronizacion'] as String))),
                      if (d['ultimoTicket'] case final String ticket) t.ultimoTicket(ticket),
                      if (d['dadoDeBaja'] == true) t.dadoDeBaja,
                    ].join(' · ')),
                  ),
                  for (final turno in abiertos.where((x) => x['cajaId'] == d['id']))
                    ListTile(
                      dense: true,
                      leading: Icon(Icons.lock_open, color: tema.colorScheme.tertiary),
                      title: Text(t.turnoAbiertoDesde(formatoDiaYHora(DateTime.parse(turno['abiertoEn'] as String)))),
                      trailing: d['dadoDeBaja'] == true
                          ? TextButton(onPressed: () => _corteForzado(turno), child: Text(t.corteForzado))
                          : null,
                    ),
                  if (d['id'] != esteId)
                    OverflowBar(alignment: MainAxisAlignment.end, children: [
                      if (d['dadoDeBaja'] != true) TextButton(onPressed: () => _darDeBaja(d), child: Text(t.darDeBaja)),
                      if (d['tipo'] == 'Caja' && esteId == null)
                        TextButton(onPressed: () => _reemplazar(d), child: Text(t.reemplazarEnEste)),
                    ]),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}
