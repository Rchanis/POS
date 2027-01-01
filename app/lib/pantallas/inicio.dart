import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'entregar.dart';
import 'fiado.dart';
import 'listos_para_entregar.dart';
import 'turno.dart';

class Inicio extends StatelessWidget {
  const Inicio({super.key, required this.caja, required this.alAbrirEncargo});

  final Caja caja;
  final ValueChanged<String> alAbrirEncargo;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                Textos.of(context).saludo(caja.usuario!.nombre),
                style: estilos.headlineSmall,
              ),
              Text(fecha(DateTime.now()), style: estilos.bodyMedium),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: ResumenDeCaja(caja: caja),
        ),
        if (caja.encendida(Funcion.encargos)) ...[
          const SizedBox(height: 24),
          ListosParaEntregar(caja: caja, alAbrir: alAbrirEncargo),
          EncargosPorResolver(caja: caja, alAbrir: alAbrirEncargo),
          if (caja.usuario!.esDueno) ClientesSobreSuLimite(caja: caja),
        ],
      ],
    );
  }
}
