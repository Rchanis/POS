import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'turno.dart';

class Inicio extends StatelessWidget {
  const Inicio({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          Textos.of(context).saludo(caja.usuario!.nombre),
          style: estilos.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(fecha(DateTime.now()), style: estilos.bodyMedium),
        ResumenDeCaja(caja: caja),
      ],
    );
  }
}
