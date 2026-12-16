import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../catalogo/catalogo_remoto.dart';
import '../catalogo/inventario_remoto.dart';
import '../caja/venta.dart' show NegocioEnSoloConsulta;
import '../catalogo/producto.dart';
import '../formato.dart';
import '../catalogo/importacion.dart';
import '../documentos/compartir.dart';
import '../l10n/textos.dart';
import 'importacion.dart';
import 'editor_producto.dart';
import 'entrada.dart';

/// Mensaje claro para un error de una acción que pide conexión.
String mensajeDeError(Textos t, Object error) => switch (error) {
      SinConexion() => t.necesitaInternet,
      NegocioEnSoloConsulta() => t.soloConsultaNoVende,
      ErrorApi(:final mensaje) => mensaje,
      _ => t.errorInesperado(error.toString()),
    };

/// Lista de Productos del Dueño, con alta y edición. Pide conexión.
class PantallaProductos extends StatefulWidget {
  const PantallaProductos({super.key, required this.catalogo});

  final CatalogoRemoto catalogo;

  @override
  State<PantallaProductos> createState() => _PantallaProductosState();
}

class _PantallaProductosState extends State<PantallaProductos> {
  late Future<List<Producto>> _productos = widget.catalogo.productos();

  void _recargar() => setState(() => _productos = widget.catalogo.productos());

  Future<void> _abrirFormulario([Producto? producto]) async {
    final guardado = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => EditorProducto(catalogo: widget.catalogo, producto: producto),
    ));
    if (guardado == true) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.productos), actions: [
        TextButton(
          onPressed: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PantallaPorCompletar(catalogo: widget.catalogo)));
            _recargar();
          },
          child: Text(t.porCompletar),
        ),
        PopupMenuButton<String>(
          onSelected: (opcion) async {
            if (opcion == 'importar') {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PantallaImportacion(catalogo: widget.catalogo)));
              _recargar();
            } else {
              try {
                await Compartir.archivo(await ImportacionRemota(widget.catalogo.api).exportar(), 'Catálogo.xlsx');
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
              }
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'importar', child: Text(t.importarCatalogo)),
            PopupMenuItem(value: 'exportar', child: Text(t.exportarCatalogo)),
          ],
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirFormulario,
        icon: const Icon(Icons.add),
        label: Text(t.nuevoProducto),
      ),
      body: FutureBuilder(
        future: _productos,
        builder: (context, estado) {
          if (estado.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(mensajeDeError(t, estado.error!)),
                TextButton(onPressed: _recargar, child: Text(t.reintentar)),
              ]),
            );
          }
          final productos = estado.data;
          if (productos == null) return const Center(child: CircularProgressIndicator());
          if (productos.isEmpty) return Center(child: Text(t.sinProductos));
          return ListView(children: [
            for (final p in productos)
              ListTile(
                title: Text(p.nombre),
                subtitle: Text(p.precio == null
                    ? p.unidadBase.nombre
                    : t.precioPorUnidad(formatoQuetzales(p.precio!), p.unidadBase.nombre)),
                trailing: p.llevaExistencias
                    ? TextButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => PantallaHistorial(producto: p, inventario: InventarioRemoto(widget.catalogo.api)),
                        )),
                        child: Text(p.existenciasComoTexto),
                      )
                    : null,
                onTap: () => _abrirFormulario(p),
              ),
          ]);
        },
      ),
    );
  }
}

/// "Por completar": Altas rápidas y Productos sin Costo o sin Existencias, para terminarlos después.
class PantallaPorCompletar extends StatefulWidget {
  const PantallaPorCompletar({super.key, required this.catalogo});

  final CatalogoRemoto catalogo;

  @override
  State<PantallaPorCompletar> createState() => _PantallaPorCompletarState();
}

class _PantallaPorCompletarState extends State<PantallaPorCompletar> {
  late Future<List<Producto>> _productos = widget.catalogo.porCompletar();

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.porCompletar)),
      body: FutureBuilder(
        future: _productos,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final productos = estado.data;
          if (productos == null) return const Center(child: CircularProgressIndicator());
          if (productos.isEmpty) return Center(child: Text(t.nadaPorCompletar));
          return ListView(children: [
            for (final p in productos)
              ListTile(
                title: Text(p.nombre),
                subtitle: Text([
                  if (p.altaRapida) t.altaRapida,
                  if (p.llevaExistencias && p.costo == null) t.sinCosto,
                  if (p.llevaExistencias && p.existencias.milesimas == 0) t.sinExistencias,
                ].join(' · ')),
                onTap: () async {
                  final guardado = await Navigator.of(context).push<bool>(MaterialPageRoute(
                    builder: (_) => EditorProducto(catalogo: widget.catalogo, producto: p),
                  ));
                  if (guardado == true) setState(() => _productos = widget.catalogo.porCompletar());
                },
              ),
          ]);
        },
      ),
    );
  }
}
