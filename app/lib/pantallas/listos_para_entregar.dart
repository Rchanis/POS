import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'encargos.dart';
import 'llegada.dart';
import 'piezas.dart';

/// Los Encargos con algo ya en la tienda, aunque falte que llegue lo demás.
class ListosParaEntregar extends StatelessWidget {
  const ListosParaEntregar({
    super.key,
    required this.caja,
    required this.alAbrir,
  });

  final Caja caja;

  /// Con el id del Encargo que se tocó.
  final ValueChanged<String> alAbrir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final listos = [
      for (final e in caja.encargos.lista)
        if (e.enLaTienda.isNotEmpty) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Text(textos.listosParaEntregar, style: estilos.titleMedium),
        ),
        if (listos.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(textos.nadaPorEntregar, style: estilos.bodyMedium),
          ),
        for (final e in listos)
          Fila(
            titulo: nombreDelCliente(caja, e),
            detalle: textos.cosasYFalta(
              cosas(e.enLaTienda),
              quetzales(e.faltaPagarDeLoQueLlego),
            ),
            alTocar: () => alAbrir(e.id),
            derecha: OutlinedButton(
              onPressed: () => avisarQueLlego(context, caja, e),
              child: Text(textos.avisar),
            ),
          ),
      ],
    );
  }
}
