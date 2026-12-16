import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../documentos/compartir.dart';
import '../documentos/documento.dart';
import '../documentos/ticket.dart';
import '../l10n/textos.dart';

/// Botones para compartir el Ticket de una Venta o de un Abono como PDF o por WhatsApp. Funcionan sin conexión.
class BotonesCompartirTicket extends StatelessWidget {
  BotonesCompartirTicket({super.key, required this.motor, required Venta venta})
      : _armar = ((config, t) => Ticket.deVenta(venta, config, t));

  BotonesCompartirTicket.deAbono({super.key, required this.motor, required Abono abono})
      : _armar = ((config, t) => Ticket.deAbono(abono, config, t));

  BotonesCompartirTicket.deDevolucion({super.key, required this.motor, required Devolucion devolucion})
      : _armar = ((config, t) => Ticket.deDevolucion(devolucion, config, t));

  BotonesCompartirTicket.deCorte({super.key, required this.motor, required Corte corte})
      : _armar = ((config, t) => Ticket.deCorte(corte, config, t));

  final MotorCaja motor;
  final Documento Function(ConfiguracionCaja, Textos) _armar;

  Future<void> _compartir(BuildContext context, {required bool pdf}) async {
    final t = Textos.of(context);
    final documento = _armar((await motor.configuracion())!, t);
    await (pdf ? Compartir.comoPdf(documento) : Compartir.comoTexto(documento));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: t.compartirPdf,
        icon: const Icon(Icons.picture_as_pdf_outlined),
        onPressed: () => _compartir(context, pdf: true),
      ),
      IconButton(
        tooltip: t.compartirWhatsapp,
        icon: const Icon(Icons.chat_outlined),
        onPressed: () => _compartir(context, pdf: false),
      ),
    ]);
  }
}
