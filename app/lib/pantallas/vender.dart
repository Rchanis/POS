import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'nuevo_encargo.dart';

/// El buscador del catálogo. Todavía no vende: el MVP le agrega la Venta en curso.
class Vender extends StatefulWidget {
  const Vender({super.key, required this.caja, required this.alAnotar});

  final Caja caja;

  /// Con el id del Encargo que se anotó desde aquí.
  final ValueChanged<String> alAnotar;

  @override
  State<Vender> createState() => _VenderState();
}

class _VenderState extends State<Vender> {
  final _buscado = TextEditingController();

  @override
  void dispose() {
    _buscado.dispose();
    super.dispose();
  }

  Future<void> _anotar() async {
    final id = await nuevoEncargo(
      context,
      widget.caja,
      que: _buscado.text.trim(),
    );
    if (id != null && mounted) widget.alAnotar(id);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final buscado = paraBuscar(_buscado.text);
    final encontrados = [
      for (final p in widget.caja.productos)
        if (paraBuscar(p.nombre).contains(buscado)) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _buscado,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: textos.buscarProducto,
              prefixIcon: const Icon(Icons.search),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final p in encontrados) ...[
                ListTile(
                  title: Text(p.nombre),
                  trailing: Text(
                    quetzales(p.precio),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const Divider(),
              ],
              if (buscado.isNotEmpty) ...[
                Vacio(
                  encontrados.isEmpty
                      ? textos.noEstaEnLaTienda
                      : textos.noEsLoQueBusca,
                ),
                if (widget.caja.encendida(Funcion.encargos))
                  Center(
                    child: FilledButton(
                      onPressed: _anotar,
                      child: Text(textos.anotarComoEncargo),
                    ),
                  ),
              ] else if (encontrados.isEmpty)
                Vacio(textos.sinProductos),
            ],
          ),
        ),
      ],
    );
  }
}
