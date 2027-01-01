import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'errores.dart';
import 'mensaje.dart';

/// Marca que una cosa del Encargo ya está en la tienda. Pide conexión.
class BotonLlego extends StatefulWidget {
  const BotonLlego({
    super.key,
    required this.caja,
    required this.encargoId,
    required this.lineaId,
  });

  final Caja caja;
  final String encargoId;
  final String lineaId;

  @override
  State<BotonLlego> createState() => _BotonLlegoState();
}

class _BotonLlegoState extends State<BotonLlego> {
  bool _guardando = false;

  Future<void> _marcar() async {
    setState(() => _guardando = true);
    try {
      await widget.caja.encargos.marcarLlego(widget.encargoId, widget.lineaId);
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.tertiary,
    ),
    onPressed: _guardando ? null : _marcar,
    child: Text(Textos.of(context).llego),
  );
}

/// Abre el mensaje para decirle al Cliente qué llegó y cuánto le falta pagar por eso.
Future<void> avisarQueLlego(BuildContext context, Caja caja, Encargo encargo) {
  final textos = Textos.of(context);
  final cliente = caja.encargos.cliente(encargo.clienteId)!;
  final falta = encargo.faltaPagarDeLoQueLlego;
  return abrirMensaje(
    context,
    caja,
    cliente,
    textos.mensajeLlego(
      cliente.nombre,
      caja.configuracion!.negocio,
      [
        for (final l in encargo.enLaTienda)
          '${cantidad(l.cantidad)} × ${l.descripcion}',
      ].join(', '),
      falta > Decimal.zero
          ? textos.mensajeFaltaPagar(quetzales(falta))
          : textos.mensajeTodoPagado,
    ),
  );
}
