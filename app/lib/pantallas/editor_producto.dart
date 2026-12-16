import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/diseno_caja.dart';

import '../catalogo/catalogo_remoto.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'catalogo_caja.dart';
import 'productos.dart';

/// Editor de Producto en frases ("Vendo Tubo PVC por metro a Q12 el metro") con la vista del Cajero.
/// Crear y editar pide conexión.
class EditorProducto extends StatefulWidget {
  const EditorProducto({super.key, required this.catalogo, this.producto});

  final CatalogoRemoto catalogo;
  final Producto? producto;

  @override
  State<EditorProducto> createState() => _EditorProductoState();
}

class _FilaPresentacion {
  _FilaPresentacion({this.id, String? nombre, this.unidad, double? equivalencia, Dinero? precio, String? codigo})
      : nombre = TextEditingController(text: nombre),
        equivalencia = TextEditingController(text: equivalencia == null ? '' : _numero(equivalencia)),
        precio = TextEditingController(text: precio?.quetzales.toStringAsFixed(2)),
        codigo = TextEditingController(text: codigo);

  final String? id;
  Unidad? unidad;
  final TextEditingController nombre;
  final TextEditingController equivalencia;
  final TextEditingController precio;
  final TextEditingController codigo;

  static String _numero(double n) => n.toStringAsFixed(5).replaceAll(RegExp(r'\.?0+$'), '');
}

class _EditorProductoState extends State<EditorProducto> {
  late final _nombre = TextEditingController(text: widget.producto?.nombre);
  late final _precio = TextEditingController(text: widget.producto?.precio?.quetzales.toStringAsFixed(2));
  late final _codigo = TextEditingController(text: widget.producto?.codigo);
  late Unidad? _unidadBase = widget.producto?.unidadBase;
  late bool _precioAlVender = widget.producto?.precioAlVender ?? false;
  late final _precioSugerido = TextEditingController(text: widget.producto?.precioSugerido?.quetzales.toStringAsFixed(2));
  late final _presentaciones = [
    for (final p in widget.producto?.presentaciones ?? const <Presentacion>[])
      _FilaPresentacion(
          id: p.id, nombre: p.nombre, unidad: p.unidad, equivalencia: p.equivalencia, precio: p.precio, codigo: p.codigo),
  ];
  late final _almacenNombre = TextEditingController(text: widget.producto?.unidadAlmacen?.nombre);
  late final _almacenEquivalencia = TextEditingController(
      text: widget.producto?.unidadAlmacen == null ? '' : _FilaPresentacion._numero(widget.producto!.unidadAlmacen!.equivalencia));
  late String? _categoriaId = widget.producto?.categoriaId;
  late String? _color = widget.producto?.color;
  late String? _foto = widget.producto?.foto;
  late bool _llevaExistencias = widget.producto?.llevaExistencias ?? true;
  List<Categoria> _categorias = const [];
  List<Unidad> _unidades = Unidades.predefinidas;
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    widget.catalogo.unidadesPropias().then((propias) {
      if (mounted) setState(() => _unidades = [...Unidades.predefinidas, ...propias]);
    }, onError: (_) {});
    widget.catalogo.categorias().then((categorias) {
      if (mounted) setState(() => _categorias = categorias);
    }, onError: (_) {});
  }

  Future<void> _elegirFoto() async {
    final archivos = await FilePicker.pickFiles(type: FileType.image);
    if (archivos.isEmpty) return;
    final bytes = await archivos.single.readAsBytes();
    setState(() => _foto = base64Encode(bytes));
  }

  Dinero? get _precioBase => Dinero.leer(_precio.text);

  double? _leerNumero(String texto) => double.tryParse(texto.trim().replaceAll(',', ''));

  /// La Producto como quedaría, para la vista del Cajero.
  Producto? get _borrador {
    final unidad = _unidadBase;
    if (unidad == null) return null;
    return Producto(
      id: widget.producto?.id ?? '',
      nombre: _nombre.text.trim(),
      unidadBase: unidad,
      precio: _precioBase,
      precioAlVender: _precioAlVender,
      presentaciones: [
        for (final (i, f) in _presentaciones.indexed)
          if (f.unidad != null && _leerNumero(f.equivalencia.text) != null)
            Presentacion(
              id: f.id ?? 'nueva-$i',
              nombre: f.nombre.text.trim().isEmpty ? null : f.nombre.text.trim(),
              unidad: f.unidad!,
              equivalencia: _leerNumero(f.equivalencia.text)!,
              precio: Dinero.leer(f.precio.text) ?? _sugerido(f) ?? Dinero.cero,
            ),
      ],
    );
  }

  Dinero? _sugerido(_FilaPresentacion f) {
    final base = _precioBase;
    final equivalencia = _leerNumero(f.equivalencia.text);
    return base == null || equivalencia == null ? null : Precio.sugeridoPresentacion(base, equivalencia);
  }

  /// El precio normal, si el escrito es distinto (aviso suave, no bloquea).
  Dinero? _avisoPrecio(_FilaPresentacion f) {
    final sugerido = _sugerido(f);
    final precio = Dinero.leer(f.precio.text);
    return sugerido != null && precio != null && precio != sugerido ? sugerido : null;
  }

  void _elegirUnidadPresentacion(_FilaPresentacion fila, Unidad unidad) {
    setState(() {
      fila.unidad = unidad;
      // En una unidad estándar la Equivalencia se llena sola.
      final estandar = _unidadBase == null ? null : Medidas.equivalenciaEstandar(unidad, _unidadBase!);
      if (estandar != null) fila.equivalencia.text = _FilaPresentacion._numero(estandar);
    });
  }

  Future<void> _nuevaUnidad() async {
    final t = Textos.of(context);
    final codigo = TextEditingController();
    final nombre = TextEditingController();
    final plural = TextEditingController();
    var decimales = 0;
    final creada = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialogo) => AlertDialog(
          title: Text(t.nuevaUnidad),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nombre, decoration: InputDecoration(labelText: t.nombre)),
            TextField(controller: plural, decoration: InputDecoration(labelText: t.plural)),
            TextField(controller: codigo, maxLength: 3, decoration: InputDecoration(labelText: t.abreviatura)),
            DropdownButtonFormField<int>(
              initialValue: decimales,
              decoration: InputDecoration(labelText: t.aceptaDecimales),
              items: [for (var d = 0; d <= 3; d++) DropdownMenuItem(value: d, child: Text('$d'))],
              onChanged: (d) => setStateDialogo(() => decimales = d!),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.crear)),
          ],
        ),
      ),
    );
    if (creada != true || !mounted) return;
    try {
      final unidad = await widget.catalogo.crearUnidad(
          codigo: codigo.text.trim(), nombre: nombre.text.trim(), plural: plural.text.trim(), decimales: decimales);
      setState(() => _unidades = [..._unidades, unidad]);
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(t, e));
    }
  }

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final faltan = [
      if (_nombre.text.trim().isEmpty) t.faltaNombre,
      if (_unidadBase == null) t.faltaUnidadBase,
      if (_precioBase == null && !_precioAlVender) t.faltaPrecio,
    ];
    if (faltan.isNotEmpty) {
      setState(() => _error = faltan.join(' '));
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    final almacenEquivalencia = _leerNumero(_almacenEquivalencia.text);
    try {
      await widget.catalogo.guardar(widget.producto?.id, {
        'nombre': _nombre.text.trim(),
        'unidadBase': _unidadBase!.codigo,
        'precio': _precioBase?.quetzales,
        'precioAlVender': _precioAlVender,
        'precioSugerido': _precioAlVender ? Dinero.leer(_precioSugerido.text)?.quetzales : null,
        'codigo': _codigo.text.trim(),
        'presentaciones': [
          for (final f in _presentaciones)
            if (f.unidad != null)
              {
                'id': f.id,
                'nombre': f.nombre.text.trim(),
                'unidad': f.unidad!.codigo,
                'equivalencia': _leerNumero(f.equivalencia.text),
                'precio': Dinero.leer(f.precio.text)?.quetzales,
                'codigo': f.codigo.text.trim(),
              },
        ],
        'categoriaId': _categoriaId,
        'color': _color,
        'foto': _foto,
        'llevaExistencias': _llevaExistencias,
        if (_almacenNombre.text.trim().isNotEmpty && almacenEquivalencia != null)
          'unidadAlmacen': {
            'nombre': _almacenNombre.text.trim(),
            'plural': '${_almacenNombre.text.trim()}s',
            'equivalencia': almacenEquivalencia,
          },
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _menuUnidades(Unidad? valor, void Function(Unidad) alElegir, {bool habilitado = true}) => DropdownButton<Unidad>(
        value: valor != null && _unidades.contains(valor) ? valor : null,
        hint: const Text('…'),
        items: [for (final u in _unidades) DropdownMenuItem(value: u, child: Text(u.nombre))],
        onChanged: habilitado ? (u) => alElegir(u!) : null,
      );

  Widget _campo(TextEditingController control, {double ancho = 90, String? prefijo, String? pista}) => SizedBox(
        width: ancho,
        child: TextField(
          controller: control,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: prefijo, hintText: pista, isDense: true),
          onChanged: (_) => setState(() {}),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final unidad = _unidadBase;
    final borrador = _borrador;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.producto == null ? t.nuevoProducto : t.editarProducto),
        actions: [TextButton(onPressed: _guardando ? null : _guardar, child: Text(t.guardar))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          Text(t.vendo),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _nombre,
              decoration: InputDecoration(hintText: t.nombre, isDense: true),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Text(t.por),
          _menuUnidades(unidad, (u) => setState(() => _unidadBase = u)),
          Text(t.aPrecio),
          _campo(_precio, prefijo: 'Q'),
          if (unidad != null) Text(t.elUnidad(unidad.nombre)),
        ]),
        TextButton.icon(onPressed: _nuevaUnidad, icon: const Icon(Icons.straighten), label: Text(t.nuevaUnidad)),
        CheckboxListTile(
          value: _precioAlVender,
          title: Text(t.precioAlVender),
          onChanged: (v) => setState(() => _precioAlVender = v!),
        ),
        if (_precioAlVender)
          SizedBox(width: 220, child: TextField(
            controller: _precioSugerido,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t.precioSugerido, prefixText: 'Q'),
          )),
        CheckboxListTile(
          value: _llevaExistencias,
          title: Text(t.llevaExistencias),
          onChanged: (v) => setState(() => _llevaExistencias = v!),
        ),
        const Divider(),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          Text(t.categoria),
          DropdownButton<String?>(
            value: _categorias.any((c) => c.id == _categoriaId) ? _categoriaId : null,
            items: [
              DropdownMenuItem(child: Text(t.sinCategoria)),
              for (final c in _categorias) DropdownMenuItem(value: c.id, child: Text(c.nombre)),
            ],
            onChanged: (id) => setState(() => _categoriaId = id),
          ),
        ]),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          Text(t.colorDelBoton),
          for (final c in coloresDeBoton)
            InkWell(
              onTap: () => setState(() => _color = _color == c ? null : c),
              child: CircleAvatar(
                radius: 14,
                backgroundColor: colorDeTexto(c),
                child: _color == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
              ),
            ),
        ]),
        Row(children: [
          TextButton.icon(onPressed: _elegirFoto, icon: const Icon(Icons.photo_outlined), label: Text(t.fotoDelBoton)),
          if (_foto != null) ...[
            SizedBox(width: 48, height: 48, child: Image.memory(base64Decode(_foto!), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _foto = null)),
          ],
        ]),
        const Divider(),
        for (final fila in _presentaciones) ...[
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
            Text(t.tambienVendo),
            _menuUnidades(fila.unidad, (u) => _elegirUnidadPresentacion(fila, u), habilitado: unidad != null),
            Text(t.de),
            _campo(fila.equivalencia, ancho: 80, pista: t.equivalencia),
            if (unidad != null) Text(unidad.plural),
            Text(t.aPrecio),
            _campo(fila.precio, prefijo: 'Q', pista: _sugerido(fila)?.quetzales.toStringAsFixed(2)),
            SizedBox(
              width: 160,
              child: TextField(controller: fila.nombre, decoration: InputDecoration(hintText: t.nombreOpcional, isDense: true),
                  onChanged: (_) => setState(() {})),
            ),
            SizedBox(
              width: 140,
              child: TextField(controller: fila.codigo, decoration: InputDecoration(hintText: t.codigoDeBarras, isDense: true)),
            ),
            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _presentaciones.remove(fila))),
          ]),
          if (_avisoPrecio(fila) case final sugerido?)
            Text(t.precioNormalSerian(formatoQuetzales(sugerido)), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
        ],
        TextButton.icon(
          onPressed: () => setState(() => _presentaciones.add(_FilaPresentacion())),
          icon: const Icon(Icons.add),
          label: Text(t.agregarPresentacion),
        ),
        const Divider(),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Text(t.loGuardoEn),
          SizedBox(
            width: 120,
            child: TextField(controller: _almacenNombre, decoration: InputDecoration(hintText: t.unidadAlmacenNombre, isDense: true)),
          ),
          Text(t.de),
          _campo(_almacenEquivalencia, ancho: 80),
          if (unidad != null) Text(unidad.plural),
        ]),
        SizedBox(
          width: 220,
          child: TextField(controller: _codigo, decoration: InputDecoration(labelText: t.codigoDeBarras)),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 24),
        Text(t.comoLoVeElCajero, style: Theme.of(context).textTheme.titleMedium),
        if (borrador != null)
          Card(
            child: Column(children: [
              ListTile(title: Text(borrador.nombre.isEmpty ? '…' : borrador.nombre)),
              for (final forma in borrador.formasDeVenta)
                ListTile(
                  dense: true,
                  title: Text(forma.nombrePropio ?? t.porUnidad(forma.unidad.nombre)),
                  trailing: Text(formatoQuetzales(forma.precio)),
                ),
            ]),
          ),
      ]),
    );
  }
}
