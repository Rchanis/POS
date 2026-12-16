import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Las Ventas que subieron las Cajas, para el Dueño. Pide conexión.
class PantallaVentas extends StatefulWidget {
  const PantallaVentas({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaVentas> createState() => _PantallaVentasState();
}

class _PantallaVentasState extends State<PantallaVentas> {
  late Future<List<Map<String, Object?>>> _ventas = _cargar();

  Future<List<Map<String, Object?>>> _cargar() async =>
      (await widget.api.get('/ventas') as List<Object?>).cast<Map<String, Object?>>();

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.ventas)),
      body: FutureBuilder(
        future: _ventas,
        builder: (context, estado) {
          if (estado.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(mensajeDeError(t, estado.error!)),
                TextButton(onPressed: () => setState(() => _ventas = _cargar()), child: Text(t.reintentar)),
              ]),
            );
          }
          final ventas = estado.data;
          if (ventas == null) return const Center(child: CircularProgressIndicator());
          if (ventas.isEmpty) return Center(child: Text(t.sinVentas));
          return ListView(children: [
            for (final v in ventas)
              ListTile(
                title: Text(v['numero'] as String),
                subtitle: Text(() {
                  final fecha = DateTime.parse(v['fechaHora'] as String);
                  final texto = '${formatoFecha(fecha)} ${formatoHora(fecha)}';
                  return v['estado'] == 'anulada' ? '$texto · ${t.anulada}' : texto;
                }()),
                trailing: Text(formatoQuetzales(Dinero.deQuetzales(v['total'] as num))),
              ),
          ]);
        },
      ),
    );
  }
}
