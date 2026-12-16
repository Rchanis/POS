import 'package:material_ui/material_ui.dart';

import '../caja/diseno_caja.dart';
import '../catalogo/catalogo_remoto.dart';
import '../catalogo/producto.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// El Dueño organiza su catálogo: Categorías y el Diseño de caja de cada Caja. Pide conexión.
class PantallaDisenoDeCaja extends StatefulWidget {
  const PantallaDisenoDeCaja({super.key, required this.catalogo});

  final CatalogoRemoto catalogo;

  @override
  State<PantallaDisenoDeCaja> createState() => _PantallaDisenoDeCajaState();
}

class _PantallaDisenoDeCajaState extends State<PantallaDisenoDeCaja> {
  List<Categoria> _categorias = const [];
  List<CajaConDiseno> _cajas = const [];
  List<Producto> _productos = const [];
  CajaConDiseno? _caja;
  DisenoCaja _diseno = const DisenoCaja();
  Object? _error;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final (categorias, cajas, productos) =
          await (widget.catalogo.categorias(), widget.catalogo.cajas(), widget.catalogo.productos()).wait;
      setState(() {
        _categorias = categorias;
        _cajas = cajas;
        _productos = productos;
        _caja = cajas.where((c) => c.id == _caja?.id).firstOrNull ?? cajas.firstOrNull;
        _diseno = _caja?.diseno ?? const DisenoCaja();
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e);
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
      await _cargar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _nuevaCategoria() async {
    final t = Textos.of(context);
    final control = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.nuevaCategoria),
        content: TextField(controller: control, autofocus: true, decoration: InputDecoration(labelText: t.nombre)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, control.text.trim()), child: Text(t.guardar)),
        ],
      ),
    );
    if (nombre != null && nombre.isNotEmpty) await _intentar(() => widget.catalogo.crearCategoria(nombre));
  }

  /// Guarda el Diseño de la Caja elegida en cuanto el Dueño cambia algo.
  void _cambiar(DisenoCaja diseno) {
    setState(() => _diseno = diseno);
    final caja = _caja;
    if (caja != null) _intentar(() => widget.catalogo.guardarDiseno(caja.id, diseno));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final ordenados = _diseno.ordenar(_productos);
    return Scaffold(
      appBar: AppBar(title: Text(t.disenoDeCaja)),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(mensajeDeError(t, _error!)))
              : CustomScrollView(slivers: [
                  SliverList.list(children: [
                    ListTile(
                      title: Text(t.categorias, style: Theme.of(context).textTheme.titleMedium),
                      trailing: IconButton(tooltip: t.nuevaCategoria, icon: const Icon(Icons.add), onPressed: _nuevaCategoria),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Wrap(spacing: 8, children: [for (final c in _categorias) Chip(label: Text(c.nombre))]),
                    ),
                    const Divider(),
                    if (_cajas.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: DropdownButton<CajaConDiseno>(
                          value: _caja,
                          items: [for (final c in _cajas) DropdownMenuItem(value: c, child: Text(c.nombre))],
                          onChanged: (c) => setState(() {
                            _caja = c;
                            _diseno = c!.diseno;
                          }),
                        ),
                      ),
                      RadioGroup<TipoDiseno>(
                        groupValue: _diseno.tipo,
                        onChanged: (tipo) => _cambiar(_diseno.copiar(tipo: tipo)),
                        child: Column(children: [
                          RadioListTile(value: TipoDiseno.botones, title: Text(t.disenoBotones)),
                          RadioListTile(value: TipoDiseno.lista, title: Text(t.disenoLista)),
                        ]),
                      ),
                      if (_diseno.tipo == TipoDiseno.lista)
                        SwitchListTile(
                          value: _diseno.mostrarExistencias,
                          title: Text(t.mostrarExistencias),
                          onChanged: (v) => _cambiar(_diseno.copiar(mostrarExistencias: v)),
                        )
                      else ...[
                        ListTile(
                          title: Text(t.tamanoBotones),
                          subtitle: SegmentedButton<TamanoBoton>(
                            segments: [
                              ButtonSegment(value: TamanoBoton.chico, label: Text(t.chico)),
                              ButtonSegment(value: TamanoBoton.mediano, label: Text(t.mediano)),
                              ButtonSegment(value: TamanoBoton.grande, label: Text(t.grande)),
                            ],
                            selected: {_diseno.tamano},
                            onSelectionChanged: (s) => _cambiar(_diseno.copiar(tamano: s.single)),
                          ),
                        ),
                        ListTile(title: Text(t.ordenarBotones)),
                      ],
                    ],
                  ]),
                  if (_caja != null && _diseno.tipo == TipoDiseno.botones)
                    SliverReorderableList(
                      itemCount: ordenados.length,
                      onReorderItem: (de, a) {
                        final ids = [for (final p in ordenados) p.id];
                        ids.insert(a, ids.removeAt(de));
                        _cambiar(_diseno.copiar(orden: ids));
                      },
                      itemBuilder: (context, i) => ReorderableDragStartListener(
                        key: ValueKey(ordenados[i].id),
                        index: i,
                        child: ListTile(leading: const Icon(Icons.drag_handle), title: Text(ordenados[i].nombre)),
                      ),
                    ),
                ]),
    );
  }
}
