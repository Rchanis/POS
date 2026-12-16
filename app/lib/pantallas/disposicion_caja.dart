import 'package:material_ui/material_ui.dart';

import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// Desde este ancho (tablet y compu) la Venta en curso va a la derecha; en celular, en una barra abajo.
const anchoParaPanelLateral = 720.0;

/// La disposición de la pantalla de caja según el ancho: Venta en curso a la derecha en tablet y compu,
/// o una barra abajo en celular ("3 líneas · Q197.00 · Cobrar") que abre la Venta en curso.
class DisposicionCaja extends StatelessWidget {
  const DisposicionCaja({
    super.key,
    required this.catalogo,
    required this.ventaEnCurso,
    required this.lineas,
    required this.total,
    required this.alCobrar,
    required this.alAbrirVenta,
  });

  final Widget catalogo;
  final Widget ventaEnCurso;
  final int lineas;
  final Dinero total;
  final VoidCallback alCobrar;
  final VoidCallback alAbrirVenta;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, limites) {
      if (limites.maxWidth >= anchoParaPanelLateral) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: catalogo),
          const VerticalDivider(width: 1),
          SizedBox(key: const Key('panel-lateral'), width: 360, child: ventaEnCurso),
        ]);
      }
      return Column(children: [
        Expanded(child: catalogo),
        BarraVenta(lineas: lineas, total: total, alCobrar: alCobrar, alTocar: alAbrirVenta),
      ]);
    });
  }
}

/// "3 líneas · Q197.00 · Cobrar".
class BarraVenta extends StatelessWidget {
  const BarraVenta({super.key, required this.lineas, required this.total, required this.alCobrar, required this.alTocar});

  final int lineas;
  final Dinero total;
  final VoidCallback alCobrar;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Material(
      key: const Key('barra-venta'),
      elevation: 8,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            Expanded(child: Text('${t.lineas(lineas)} · ${formatoQuetzales(total)}', style: Theme.of(context).textTheme.titleMedium)),
            FilledButton(onPressed: lineas == 0 ? null : alCobrar, child: Text(t.cobrar)),
          ]),
        ),
      ),
    );
  }
}
