import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../l10n/textos.dart';

/// El aviso de gracia o de Solo consulta; nada si el pago está al día.
class AvisoEstadoDePago extends StatelessWidget {
  const AvisoEstadoDePago({super.key, required this.estado, this.diasParaSoloConsulta});

  final EstadoDePago estado;
  final int? diasParaSoloConsulta;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final colores = Theme.of(context).colorScheme;
    return switch (estado) {
      EstadoDePago.normal => const SizedBox.shrink(),
      EstadoDePago.gracia => MaterialBanner(
        leading: const Icon(Icons.schedule),
        content: Text(t.pagoEnGracia(diasParaSoloConsulta ?? 0)),
        actions: const [SizedBox.shrink()],
      ),
      EstadoDePago.soloConsulta => MaterialBanner(
        backgroundColor: colores.errorContainer,
        leading: const Icon(Icons.lock_outline),
        content: Text(t.pagoSoloConsulta),
        actions: const [SizedBox.shrink()],
      ),
    };
  }
}
