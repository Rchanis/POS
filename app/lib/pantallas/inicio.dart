import 'package:material_ui/material_ui.dart';

import '../aplicacion.dart';
import '../catalogo/catalogo_remoto.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Inicio del Usuario: el nombre de su Negocio y lo que puede hacer.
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t.hola(aplicacion.sesion?.nombre ?? ''), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          if (aplicacion.sesion?.esDueno ?? false)
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(t.productos),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaProductos(catalogo: CatalogoRemoto(aplicacion.api)),
              )),
            ),
        ],
      ),
    );
  }
}
