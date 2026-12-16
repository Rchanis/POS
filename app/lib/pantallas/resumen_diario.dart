import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import '../notificaciones.dart';
import 'productos.dart';

/// El Resumen diario: a qué hora llega la notificación (9:00 p. m. por defecto), apagarlo, y cómo va el de hoy.
class PantallaResumenDiario extends StatefulWidget {
  const PantallaResumenDiario({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaResumenDiario> createState() => _PantallaResumenDiarioState();
}

class _PantallaResumenDiarioState extends State<PantallaResumenDiario> {
  late Future<AjustesResumenDiario> _ajustes = _cargar();
  late final Future<Map<String, Object?>> _hoy = widget.api.get('/resumen-diario').then((j) => j as Map<String, Object?>);

  Future<AjustesResumenDiario> _cargar() async =>
      AjustesResumenDiario.deJson(await widget.api.get('/resumen-diario/ajustes') as Map<String, Object?>);

  Future<void> _guardar(AjustesResumenDiario ajustes) async {
    final t = Textos.of(context);
    try {
      await widget.api.put('/resumen-diario/ajustes', ajustes.aJson());
      setState(() => _ajustes = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _elegirHora(AjustesResumenDiario actual) async {
    final partes = actual.hora.split(':');
    final elegida = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(partes[0]), minute: int.parse(partes[1])),
    );
    if (elegida == null) return;
    final hora = '${elegida.hour.toString().padLeft(2, '0')}:${elegida.minute.toString().padLeft(2, '0')}';
    await _guardar(AjustesResumenDiario(encendido: actual.encendido, hora: hora));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.resumenDiario)),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        FutureBuilder(
          future: _ajustes,
          builder: (context, snap) {
            if (snap.hasError) return Text(mensajeDeError(t, snap.error!));
            final a = snap.data;
            if (a == null) return const LinearProgressIndicator();
            return Column(children: [
              SwitchListTile(
                title: Text(t.recibirResumenDiario),
                subtitle: Text(t.resumenDiarioAyuda),
                value: a.encendido,
                onChanged: (v) => _guardar(AjustesResumenDiario(encendido: v, hora: a.hora)),
              ),
              ListTile(
                enabled: a.encendido,
                leading: const Icon(Icons.schedule),
                title: Text(t.horaDelResumen),
                trailing: Text(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(
                  hour: int.parse(a.hora.split(':')[0]),
                  minute: int.parse(a.hora.split(':')[1]),
                ))),
                onTap: a.encendido ? () => _elegirHora(a) : null,
              ),
            ]);
          },
        ),
        const Divider(),
        FutureBuilder(
          future: _hoy,
          builder: (context, snap) {
            final r = snap.data;
            if (r == null) return const SizedBox.shrink();
            Dinero q(String k) => Dinero.deQuetzales(r[k] as num);
            return Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ListTile(title: Text(t.resumenDeHoy, style: Theme.of(context).textTheme.titleMedium)),
                ListTile(dense: true, title: Text(t.ventasNetas), trailing: Text('${formatoQuetzales(q('ventasNetas'))} (${r['numeroDeVentas']})')),
                ListTile(dense: true, title: Text(t.ganancia), trailing: Text(formatoQuetzales(q('ganancia')))),
                ListTile(dense: true, title: Text(t.diferenciaDeCortes), trailing: Text(formatoQuetzales(q('diferenciaDeCortes')))),
                ListTile(dense: true, title: Text(t.anulacionesYDevoluciones), trailing: Text('${r['anulaciones']} · ${r['devoluciones']}')),
                ListTile(dense: true, title: Text(t.existenciasBajas), trailing: Text('${r['existenciasBajas']}')),
                ListTile(dense: true, title: Text(t.turnosAbiertos), trailing: Text('${r['turnosAbiertos']}')),
              ]),
            );
          },
        ),
      ]),
    );
  }
}
