import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../catalogo/catalogo_remoto.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// Mensaje claro para un error de una acción que pide conexión.
String mensajeDeError(Textos t, Object error) => switch (error) {
      SinConexion() => t.necesitaInternet,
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
    final guardado = await showDialog<bool>(
      context: context,
      builder: (_) => FormularioProducto(catalogo: widget.catalogo, producto: producto),
    );
    if (guardado == true) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.productos)),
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
                onTap: () => _abrirFormulario(p),
              ),
          ]);
        },
      ),
    );
  }
}

/// Alta o edición de un Producto: nombre, Unidad base y precio son obligatorios.
class FormularioProducto extends StatefulWidget {
  const FormularioProducto({super.key, required this.catalogo, this.producto});

  final CatalogoRemoto catalogo;
  final Producto? producto;

  @override
  State<FormularioProducto> createState() => _FormularioProductoState();
}

class _FormularioProductoState extends State<FormularioProducto> {
  late final _nombre = TextEditingController(text: widget.producto?.nombre);
  late final _precio = TextEditingController(text: widget.producto?.precio?.quetzales.toStringAsFixed(2));
  late Unidad? _unidad = widget.producto?.unidadBase;
  final _faltan = <String>[];
  String? _error;
  bool _guardando = false;

  bool get _editando => widget.producto != null;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final precio = Dinero.leer(_precio.text);
    setState(() {
      _error = null;
      _faltan
        ..clear()
        ..addAll([
          if (_nombre.text.trim().isEmpty) t.faltaNombre,
          if (_unidad == null) t.faltaUnidadBase,
          if (_precio.text.trim().isEmpty) t.faltaPrecio else if (precio == null || precio.esNegativo) t.precioInvalido,
        ]);
    });
    if (_faltan.isNotEmpty) return;
    setState(() => _guardando = true);
    try {
      if (_editando) {
        await widget.catalogo.editar(widget.producto!.id, nombre: _nombre.text.trim(), precio: precio!);
      } else {
        await widget.catalogo.crear(nombre: _nombre.text.trim(), unidadBase: _unidad!, precio: precio!);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(_editando ? t.editarProducto : t.nuevoProducto),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _nombre, decoration: InputDecoration(labelText: t.nombre), autofocus: true),
          DropdownButtonFormField<Unidad>(
            initialValue: _unidad,
            decoration: InputDecoration(labelText: t.unidadBase),
            items: [for (final u in Unidades.predefinidas) DropdownMenuItem(value: u, child: Text(u.nombre))],
            // La Unidad base no se cambia al editar (ticket 12 permite cambiarla mientras no tenga movimientos).
            onChanged: _editando ? null : (u) => setState(() => _unidad = u),
          ),
          TextField(
            controller: _precio,
            decoration: InputDecoration(labelText: t.precio, prefixText: 'Q'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          for (final f in [..._faltan, ?_error])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(f, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardando ? null : _guardar, child: Text(t.guardar)),
      ],
    );
  }
}
