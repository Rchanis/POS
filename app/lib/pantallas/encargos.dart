import 'package:material_ui/material_ui.dart';

import '../textos/textos.dart';
import 'con_panel.dart';

class Encargos extends StatelessWidget {
  const Encargos({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PantallaConPanel(
      contenido: Vacio(textos.encargosVacio),
      panel: Vacio(textos.encargosPanelVacio),
    );
  }
}
