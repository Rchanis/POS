import 'package:material_ui/material_ui.dart';

import '../caja/diseno_caja.dart';
import '../catalogo/conteos_remotos.dart';
import '../catalogo/producto.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Conteos de inventario abiertos y "Nuevo conteo". Se cuenta sin detener la venta, con conexión.
class PantallaConteos extends StatefulWidget {
  const PantallaConteos({
    super.key,
    required this.conteos,
    required this.esDueno,
    required this.productos,
    required this.categorias,
  });

  final ConteosRemotos conteos;
  final bool esDueno;
  final Future<List<Producto>> Function() productos;
  final Future<List<Categoria>> Function() categorias;

  @override
  State<PantallaConteos> createState() => _PantallaConteosState();
}

class _PantallaConteosState extends State<PantallaConteos> {
  late Future<List<Conteo>> _abiertos = widget.conteos.abiertos();

  Future<void> _abrir(Conteo conteo) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PantallaConteo(conteos: widget.conteos, conteoId: conteo.id, esDueno: widget.esDueno, productos: widget.productos),
    ));
    setState(() => _abiertos = widget.conteos.abiertos());
  }

  Future<void> _nuevo() async {
    final t = Textos.of(context);
    final seleccion = await showDialog<SeleccionDeConteo>(
      context: context,
      builder: (_) => _DialogoNuevoConteo(categorias: widget.categorias, productos: widget.productos),
    );
    if (seleccion == null) return;
    try {
      final conteo = await widget.conteos.crear(seleccion);
      if (mounted) await _abrir(conteo);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _programar() async {
    final t = Textos.of(context);
    final seleccion = await showDialog<SeleccionDeConteo>(
      context: context,
      builder: (_) => _DialogoNuevoConteo(categorias: widget.categorias, productos: widget.productos),
    );
    if (seleccion == null || !mounted) return;
    final frecuencia = await showDialog<FrecuenciaDeConteo>(
      context: context,
      builder: (context) => SimpleDialog(title: Text(t.cadaCuanto), children: [
        for (final f in FrecuenciaDeConteo.values)
          SimpleDialogOption(onPressed: () => Navigator.pop(context, f), child: Text(t.frecuenciaDeConteo(f.name))),
      ]),
    );
    if (frecuencia == null || !mounted) return;
    final desde = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: DateTime.now(),
    );
    if (desde == null) return;
    try {
      await widget.conteos.programar(frecuencia, desde, seleccion);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.conteoProgramado)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.conteos), actions: [
        if (widget.esDueno) TextButton(onPressed: _programar, child: Text(t.programar)),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _nuevo, icon: const Icon(Icons.add), label: Text(t.nuevoConteo)),
      body: FutureBuilder(
        future: _abiertos,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final abiertos = estado.data;
          if (abiertos == null) return const Center(child: CircularProgressIndicator());
          if (abiertos.isEmpty) return Center(child: Text(t.sinConteosAbiertos));
          return ListView(children: [
            for (final c in abiertos)
              ListTile(
                title: Text(formatoDiaYHora(c.creadoEn)),
                subtitle: Text(t.conteoAvance(c.lineas.where((l) => l.contado != null).length, c.lineas.length)),
                onTap: () => _abrir(c),
              ),
          ]);
        },
      ),
    );
  }
}

/// Las tarjetas de Conteos que tocan, para el inicio de la Caja. Sin conexión no muestra nada.
class TarjetasDeConteo extends StatefulWidget {
  const TarjetasDeConteo({super.key, required this.conteos, required this.esDueno, required this.productos});

  final ConteosRemotos conteos;
  final bool esDueno;
  final Future<List<Producto>> Function() productos;

  @override
  State<TarjetasDeConteo> createState() => _TarjetasDeConteoState();
}

class _TarjetasDeConteoState extends State<TarjetasDeConteo> {
  late Future<List<ConteoPendiente>> _pendientes = widget.conteos.pendientes().catchError((_) => <ConteoPendiente>[]);

  Future<void> _empezar(ConteoPendiente pendiente) async {
    final t = Textos.of(context);
    try {
      final conteo = await widget.conteos.empezar(pendiente.programacionId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PantallaConteo(conteos: widget.conteos, conteoId: conteo.id, esDueno: widget.esDueno, productos: widget.productos),
      ));
      setState(() => _pendientes = widget.conteos.pendientes().catchError((_) => <ConteoPendiente>[]));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return FutureBuilder(
      future: _pendientes,
      builder: (context, estado) => Column(children: [
        for (final p in estado.data ?? const <ConteoPendiente>[])
          Card(
            color: p.atrasado ? Theme.of(context).colorScheme.errorContainer : null,
            child: ListTile(
              leading: const Icon(Icons.checklist),
              title: Text(p.atrasado ? t.conteoAtrasado : t.conteoParaHoy),
              subtitle: Text(t.frecuenciaDeConteo(p.frecuencia)),
              trailing: FilledButton(onPressed: () => _empezar(p), child: Text(t.empezar)),
            ),
          ),
      ]),
    );
  }
}

class _DialogoNuevoConteo extends StatefulWidget {
  const _DialogoNuevoConteo({required this.categorias, required this.productos});

  final Future<List<Categoria>> Function() categorias;
  final Future<List<Producto>> Function() productos;

  @override
  State<_DialogoNuevoConteo> createState() => _DialogoNuevoConteoState();
}

class _DialogoNuevoConteoState extends State<_DialogoNuevoConteo> {
  late final Future<List<Categoria>> _categorias = widget.categorias();
  final _escaneados = <Producto>[];
  final _codigo = TextEditingController();

  Future<void> _escanear(String texto) async {
    final codigo = texto.trim();
    if (codigo.isEmpty) return;
    final producto = (await widget.productos()).where((p) => p.codigos.contains(codigo) || p.nombre.toLowerCase() == codigo.toLowerCase()).firstOrNull;
    _codigo.clear();
    if (producto != null && !_escaneados.any((p) => p.id == producto.id)) setState(() => _escaneados.add(producto));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(t.nuevoConteo),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ListTile(title: Text(t.contarTodos), onTap: () => Navigator.pop(context, const ContarTodos())),
            ListTile(title: Text(t.existenciasBajas), onTap: () => Navigator.pop(context, const ContarExistenciasBajas())),
            FutureBuilder(
              future: _categorias,
              builder: (context, estado) => Column(children: [
                for (final c in estado.data ?? const <Categoria>[])
                  ListTile(title: Text(c.nombre), leading: const Icon(Icons.folder_outlined), onTap: () => Navigator.pop(context, ContarCategoria(c.id))),
              ]),
            ),
            const Divider(),
            TextField(
              controller: _codigo,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.qr_code_scanner), hintText: t.escaneaOEscribe),
              onSubmitted: _escanear,
            ),
            for (final p in _escaneados) Text('• ${p.nombre}'),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        if (_escaneados.isNotEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, ContarProductos([for (final p in _escaneados) p.id])),
            child: Text(t.contarEscaneados(_escaneados.length)),
          ),
      ],
    );
  }
}

/// Un Conteo: cada Producto se cuenta en Unidad de almacén + base y se guarda al momento. El Cajero cuenta a ciegas y
/// manda a revisar; el Dueño ve la diferencia y aplica todo o por Producto.
class PantallaConteo extends StatefulWidget {
  const PantallaConteo({super.key, required this.conteos, required this.conteoId, required this.esDueno, required this.productos});

  final ConteosRemotos conteos;
  final String conteoId;
  final bool esDueno;
  final Future<List<Producto>> Function() productos;

  @override
  State<PantallaConteo> createState() => _PantallaConteoState();
}

class _PantallaConteoState extends State<PantallaConteo> {
  late Future<(Conteo, Map<String, Producto>)> _datos = _cargar();

  Future<(Conteo, Map<String, Producto>)> _cargar() async {
    final conteo = await widget.conteos.obtener(widget.conteoId);
    final productos = {for (final p in await widget.productos()) p.id: p};
    return (conteo, productos);
  }

  void _recargar() => setState(() => _datos = _cargar());

  Future<void> _contar(LineaDeConteo linea, Producto? producto) async {
    final contado = await showDialog<Cantidad>(context: context, builder: (_) => _DialogoContar(linea: linea, producto: producto));
    if (contado == null) return;
    await _intentar(() => widget.conteos.contar(widget.conteoId, linea.productoId, contado));
  }

  Future<void> _intentar(Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
      _recargar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return FutureBuilder(
      future: _datos,
      builder: (context, estado) {
        final datos = estado.data;
        return Scaffold(
          appBar: AppBar(title: Text(t.conteo), actions: [
            if (datos != null && widget.esDueno && datos.$1.estado == 'abierto')
              TextButton(onPressed: () => _intentar(() => widget.conteos.aplicar(widget.conteoId)), child: Text(t.aplicarTodo)),
            if (datos != null && !widget.esDueno)
              TextButton(onPressed: () => _intentar(() => widget.conteos.mandarARevisar(widget.conteoId)), child: Text(t.mandarARevisar)),
          ]),
          body: estado.hasError
              ? Center(child: Text(mensajeDeError(t, estado.error!)))
              : datos == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(children: [
                      for (final l in datos.$1.lineas)
                        _filaDeConteo(context, t, l, datos.$2[l.productoId]),
                    ]),
        );
      },
    );
  }

  Widget _filaDeConteo(BuildContext context, Textos t, LineaDeConteo l, Producto? producto) {
    String enUnidad(Cantidad c) => producto == null ? '${Medidas.formatoNumero(c)} ${l.unidad}' : Medidas.formato(c, producto.unidadBase);
    final detalle = [
      if (l.contado != null) t.contadoCantidad(enUnidad(l.contado!)) else t.sinContar,
      if (l.existencias != null) t.existenciasActuales(enUnidad(l.existencias!)),
      if (l.diferencia case final d? when d.milesimas != 0) t.diferenciaCantidad('${d.milesimas > 0 ? '+' : ''}${enUnidad(d)}'),
      if (l.enRevision) t.enRevision,
      if (l.aplicada) t.aplicada,
    ];
    return ListTile(
      title: Text(l.nombre),
      subtitle: Text(detalle.join(' · ')),
      onTap: l.aplicada ? null : () => _contar(l, producto),
      trailing: widget.esDueno && l.contado != null && !l.aplicada
          ? TextButton(onPressed: () => _intentar(() => widget.conteos.aplicar(widget.conteoId, [l.productoId])), child: Text(t.aplicar))
          : null,
    );
  }
}

class _DialogoContar extends StatefulWidget {
  const _DialogoContar({required this.linea, required this.producto});

  final LineaDeConteo linea;
  final Producto? producto;

  @override
  State<_DialogoContar> createState() => _DialogoContarState();
}

class _DialogoContarState extends State<_DialogoContar> {
  final _almacen = TextEditingController();
  final _base = TextEditingController();

  double? _numero(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final almacen = widget.producto?.unidadAlmacen;
    return AlertDialog(
      title: Text(widget.linea.nombre),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (almacen != null)
          TextField(
            controller: _almacen,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(suffixText: almacen.plural),
          ),
        TextField(
          controller: _base,
          autofocus: almacen == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: widget.producto?.unidadBase.plural ?? widget.linea.unidad),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(
          onPressed: () {
            if (_numero(_almacen) == null && _numero(_base) == null) return;
            Navigator.pop(context, Medidas.contadoEnBase(enAlmacen: _numero(_almacen), enBase: _numero(_base), almacen: almacen));
          },
          child: Text(t.guardar),
        ),
      ],
    );
  }
}
