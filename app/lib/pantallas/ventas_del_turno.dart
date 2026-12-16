import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'compartir_ticket.dart';

/// Las Ventas del Turno abierto de esta Caja, para reimprimir o compartir el Ticket.
class PantallaVentasDelTurno extends StatelessWidget {
  const PantallaVentasDelTurno({super.key, required this.motor});

  final MotorCaja motor;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.ventasDelTurno)),
      body: FutureBuilder<List<Venta>>(
        future: motor.ventasDelTurno(),
        builder: (context, estado) {
          final ventas = estado.data;
          if (ventas == null) return const Center(child: CircularProgressIndicator());
          if (ventas.isEmpty) return Center(child: Text(t.sinVentasEnTurno));
          return ListView(children: [
            for (final v in ventas)
              ListTile(
                title: Text('${v.numero} · ${formatoQuetzales(v.total)}'),
                subtitle: Text(formatoHora(v.fechaHora)),
                trailing: BotonesCompartirTicket(motor: motor, venta: v),
              ),
          ]);
        },
      ),
    );
  }
}
