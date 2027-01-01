import 'package:material_ui/material_ui.dart';

import '../textos/textos.dart';
import 'con_panel.dart';

class Compras extends StatelessWidget {
  const Compras({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PantallaConPanel(
      contenido: Vacio(textos.comprasVacio),
      panel: Vacio(textos.comprasPanelVacio),
    );
  }
}
