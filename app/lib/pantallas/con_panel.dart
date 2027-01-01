import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import '../textos/textos.dart';

/// Contenido a la izquierda y panel a la derecha en computadora.
/// En celular se ve uno a la vez: el panel cuando [panelAbierto], con su botón Volver si hay [alVolver].
class PantallaConPanel extends StatelessWidget {
  const PantallaConPanel({
    super.key,
    required this.contenido,
    required this.panel,
    this.panelAbierto = false,
    this.alVolver,
  });

  final Widget contenido;
  final Widget panel;
  final bool panelAbierto;
  final VoidCallback? alVolver;

  @override
  Widget build(BuildContext context) {
    final fondo = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      // Con teclado, Tab recorre el panel antes de pasar a la lista.
      child: FocusTraversalGroup(child: panel),
    );
    if (esComputadora(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: contenido),
          const VerticalDivider(),
          SizedBox(
            width: MediaQuery.sizeOf(context).width > 1100 ? 390 : 340,
            child: fondo,
          ),
        ],
      );
    }
    if (!panelAbierto) return contenido;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (alVolver != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: OutlinedButton(
                onPressed: alVolver,
                child: Text(Textos.of(context).volver),
              ),
            ),
          ),
        Expanded(child: fondo),
      ],
    );
  }
}

/// Aviso centrado de que no hay nada que mostrar.
class Vacio extends StatelessWidget {
  const Vacio(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 28),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}
