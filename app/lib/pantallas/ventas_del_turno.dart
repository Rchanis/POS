import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'anular_venta.dart';
import 'compartir_ticket.dart';
import 'devolucion.dart';

/// Las Ventas del Turno abierto de esta Caja, para reimprimir o compartir el Ticket.
class PantallaVentasDelTurno extends StatefulWidget {
  const PantallaVentasDelTurno({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<PantallaVentasDelTurno> createState() => _PantallaVentasDelTurnoState();
}

class _PantallaVentasDelTurnoState extends State<PantallaVentasDelTurno> {
  late Future<List<Venta>> _ventas = widget.motor.ventasDelTurno();

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final motor = widget.motor;
    return Scaffold(
      appBar: AppBar(title: Text(t.ventasDelTurno)),
      body: FutureBuilder<List<Venta>>(
        future: _ventas,
        builder: (context, estado) {
          final ventas = estado.data;
          if (ventas == null) return const Center(child: CircularProgressIndicator());
          if (ventas.isEmpty) return Center(child: Text(t.sinVentasEnTurno));
          return ListView(children: [
            for (final v in ventas)
              ListTile(
                title: Text('${v.numero} · ${formatoQuetzales(v.total)}'),
                subtitle: Text('${formatoHora(v.fechaHora)}${v.estado == 'anulada' ? ' · ${t.anulada}' : ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  BotonesCompartirTicket(motor: motor, venta: v),
                  if (v.estado != 'anulada')
                    IconButton(
                      tooltip: t.devolver,
                      icon: const Icon(Icons.assignment_return_outlined),
                      onPressed: () => devolverVenta(context, motor, v),
                    ),
                  if (v.estado != 'anulada')
                    IconButton(
                      tooltip: t.anularVenta,
                      icon: const Icon(Icons.block),
                      onPressed: () async {
                        if (await anularVenta(context, motor, v) != null) setState(() => _ventas = motor.ventasDelTurno());
                      },
                    ),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}
