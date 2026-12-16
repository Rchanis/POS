import 'package:material_ui/material_ui.dart';

import '../aplicacion.dart';
import '../l10n/textos.dart';

/// Inicio del Usuario: por ahora, el nombre de su Negocio.
class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(aplicacion.nombreNegocio ?? ''),
        actions: [TextButton(onPressed: aplicacion.cerrarSesion, child: Text(t.salir))],
      ),
      body: Center(child: Text(t.hola(aplicacion.sesion?.nombre ?? ''))),
    );
  }
}
