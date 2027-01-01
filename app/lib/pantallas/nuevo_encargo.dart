import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/codigos_del_proveedor.dart';
import '../caja/encargo.dart';
import '../caja/id.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'codigo_del_proveedor.dart';
import 'errores.dart';
import 'foto.dart';
import 'hoja.dart';
import 'piezas.dart';

/// Abre la hoja, con [que] ya escrito. Devuelve el id del Encargo, o nulo si se cerró sin guardar.
Future<String?> nuevoEncargo(
  BuildContext context,
  Caja caja, {
  String que = '',
}) => abrirHoja(context, caja, _NuevoEncargo(caja: caja, que: que));

class _NuevoEncargo extends StatefulWidget {
  const _NuevoEncargo({required this.caja, required this.que});

  final Caja caja;
  final String que;

  @override
  State<_NuevoEncargo> createState() => _NuevoEncargoState();
}

class _NuevoEncargoState extends State<_NuevoEncargo> {
  // Nace con la hoja: tocar Guardar otra vez después de una falla no duplica.
  final _id = nuevoId();

  /// El último que se intentó registrar. Con los mismos datos se repite su id; con otros, es otro.
  Cliente? _registrado;

  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  late final _que = TextEditingController(text: widget.que);
  final _cantidad = TextEditingController();
  final _costo = TextEditingController();
  final _precio = TextEditingController();
  final _enlace = TextEditingController();
  final _codigo = TextEditingController();
  final _nota = TextEditingController();
  late final _campos = [
    _nombre,
    _telefono,
    _que,
    _cantidad,
    _costo,
    _precio,
    _enlace,
    _codigo,
    _nota, //
  ];

  Cliente? _cliente;
  Producto? _producto;
  Uint8List? _foto;

  /// De quién es el código que se escribe.
  String? _proveedorId;
  final List<LineaDeEncargo> _lineas = [];
  final Map<String, Uint8List> _fotos = {};
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    for (final campo in _campos) {
      campo.dispose();
    }
    super.dispose();
  }

  bool get _hayBorrador => _que.text.trim().isNotEmpty;

  Decimal? get _sugerido {
    final porcentaje = widget.caja.encargos.porcentaje;
    final costo = leerNumero(_costo.text);
    return porcentaje == null || costo == null
        ? null
        : precioSugerido(costo, porcentaje);
  }

  bool get _cantidadMal =>
      _cantidad.text.trim().isNotEmpty &&
      leerNumero(_cantidad.text, decimales: 3) == null;
  bool get _costoMal =>
      _costo.text.trim().isNotEmpty &&
      leerNumero(_costo.text, cero: true) == null;
  bool get _precioMal =>
      _precio.text.trim().isNotEmpty && leerNumero(_precio.text) == null;
  bool get _enlaceMal =>
      _producto == null &&
      _enlace.text.trim().isNotEmpty &&
      !enlaceValido(_enlace.text.trim());

  /// Los de un Producto se ponen en el Producto.
  bool get _llevaCodigo =>
      _producto == null && widget.caja.codigos.proveedores.isNotEmpty;
  bool get _hayCodigo => _llevaCodigo && _codigo.text.trim().isNotEmpty;

  /// Lo que se está escribiendo, o nulo si le falta algo.
  LineaDeEncargo? _borrador(String id, String fotoId) {
    final precio = _precio.text.trim().isEmpty
        ? _sugerido
        : leerNumero(_precio.text);
    final mal =
        _cantidadMal ||
        _costoMal ||
        _precioMal ||
        _enlaceMal ||
        (_hayCodigo && _proveedorId == null);
    if (!_hayBorrador || precio == null || mal) return null;
    final enlace = _enlace.text.trim();
    return LineaDeEncargo(
      id: id,
      productoId: _producto?.id,
      descripcion: _que.text.trim(),
      cantidad: leerNumero(_cantidad.text, decimales: 3) ?? Decimal.one,
      precio: precio,
      costoEstimado: leerNumero(_costo.text, cero: true),
      enlace: _producto != null || enlace.isEmpty ? null : enlace,
      fotoId: _producto != null || _foto == null ? null : fotoId,
      codigos: [
        if (_hayCodigo) CodigoEnProveedor(_proveedorId!, _codigo.text.trim()),
      ],
    );
  }

  /// Pasa lo que se está escribiendo a la lista.
  void _agregar() {
    final fotoId = nuevoId();
    final linea = _borrador(nuevoId(), fotoId);
    if (linea == null) return;
    _lineas.add(linea);
    if (linea.fotoId != null) _fotos[fotoId] = _foto!;
    _producto = null;
    _foto = null;
    _proveedorId = null;
    for (final campo in [
      _que, _cantidad, _costo, _precio, _enlace, _codigo, //
    ]) {
      campo.clear();
    }
  }

  void _quitar(LineaDeEncargo linea) => setState(() {
    _lineas.remove(linea);
    _fotos.remove(linea.fotoId);
  });

  void _elegirProducto(Producto producto) => setState(() {
    _producto = producto;
    _que.text = producto.nombre;
    _precio.text = '${producto.precio}';
  });

  void _elegirCliente(Cliente cliente) => setState(() {
    _cliente = cliente;
    _nombre.text = cliente.nombre;
  });

  Future<void> _tomarFoto(ImageSource origen) async {
    try {
      final foto = await pedirFoto(origen);
      if (foto == null) return;
      revisarFoto(foto);
      if (mounted) {
        setState(() {
          _foto = foto;
          _error = null;
        });
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = textoDeError(Textos.of(context), error));
      }
    }
  }

  /// Nulo: la persona cerró la pregunta sin responder.
  Future<Cliente?> _registrar() async {
    final nombre = _nombre.text.trim(), telefono = _telefono.text.trim();
    final anterior = _registrado;
    final nuevo = _registrado =
        anterior != null &&
            anterior.nombre == nombre &&
            anterior.telefono == telefono
        ? anterior
        : Cliente(id: nuevoId(), nombre: nombre, telefono: telefono);
    final encargos = widget.caja.encargos;
    final cliente = await encargos.registrarCliente(nuevo);
    if (cliente.id == nuevo.id || !mounted) return cliente;
    final textos = Textos.of(context);
    final mismo = await abrirHoja<bool>(
      context,
      widget.caja,
      Builder(
        builder: (context) => Hoja(
          titulo: textos.telefonoRepetido,
          contenido: [
            Text(
              textos.telefonoRepetidoPregunta(cliente.nombre),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
          pie: Row(
            spacing: 8,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(textos.esOtro),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(textos.esElMismo),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return switch (mismo) {
      null => null,
      true => cliente,
      false => encargos.registrarCliente(nuevo, aunqueSeRepita: true),
    };
  }

  Future<void> _guardar() async {
    final textos = Textos.of(context);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      if (_cliente == null) {
        final Cliente? cliente;
        try {
          cliente = await _registrar();
        } on SinConexion {
          if (mounted) {
            setState(() => _error = textos.clienteNuevoNecesitaInternet);
          }
          return;
        }
        if (cliente == null || !mounted) return;
        _elegirCliente(cliente);
      }
      _agregar();
      final nota = _nota.text.trim();
      await widget.caja.encargos.anotar(
        Encargo(
          id: _id,
          clienteId: _cliente!.id,
          nota: nota.isEmpty ? null : nota,
          anotadoEn: DateTime.now(),
          lineas: [..._lineas],
        ),
        {..._fotos},
      );
      if (mounted) Navigator.pop(context, _id);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = textoDeError(textos, error));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final borrador = _borrador('', '');
    final clienteListo =
        _cliente != null ||
        (_nombre.text.trim().isNotEmpty &&
            _telefono.text.contains(RegExp(r'\d')));
    final sePuede =
        !_guardando &&
        clienteListo &&
        (_hayBorrador ? borrador != null : _lineas.isNotEmpty);
    final total = [
      ..._lineas,
      ?borrador,
    ].fold(Decimal.zero, (suma, l) => suma + l.total);

    return Hoja(
      titulo: textos.nuevoEncargo,
      ocupada: _guardando,
      error: _error,
      pie: BotonDePie(
        texto: textos.guardarEncargo,
        alTocar: sePuede ? _guardar : null,
      ),
      contenido: [
        ..._delCliente(textos),
        for (final linea in _lineas) _linea(textos, linea),
        _campo(
          _que,
          _lineas.isEmpty ? textos.queQuiere : textos.queMasQuiere,
          ayuda: widget.caja.codigos.seVen
              ? textos.queQuiereConCodigoAyuda
              : textos.queQuiereAyuda,
          largo: 500,
          alCambiar: () => _producto = null,
        ),
        if (_producto == null)
          ?_sugerencias([
            for (final p in widget.caja.productos)
              (
                _hayBorrador && widget.caja.codigos.coincide(p, _que.text),
                p.nombre,
                quetzales(p.precio),
                () {
                  _elegirProducto(p);
                },
              ),
          ]),
        if (_hayBorrador) ..._deLaLinea(textos, borrador),
        _campo(_nota, textos.nota, ayuda: textos.notaAyuda, largo: 1000),
        Dato(textos.total, quetzales(total), grande: true),
      ],
    );
  }

  List<Widget> _delCliente(Textos textos) => [
    _campo(
      _nombre,
      textos.cliente,
      ayuda: textos.clienteAyuda,
      debajo: switch (_cliente) {
        final cliente? => textos.clienteRegistrado(cliente.telefono),
        null => null,
      },
      largo: 200,
      alCambiar: () => _cliente = null,
    ),
    if (_cliente == null) ...[
      ?_sugerencias([
        for (final c in widget.caja.encargos.clientes)
          (
            _nombre.text.trim().isNotEmpty &&
                paraBuscar('${c.nombre} ${c.telefono}')
                    .contains(paraBuscar(_nombre.text)),
            c.nombre,
            c.telefono,
            () {
              _elegirCliente(c);
            },
          ),
      ]),
      if (_nombre.text.trim().isNotEmpty)
        _campo(
          _telefono,
          textos.telefono,
          ayuda: textos.telefonoAyuda,
          teclado: TextInputType.phone,
          largo: 40,
        ),
    ],
  ];

  Widget _linea(Textos textos, LineaDeEncargo linea) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${cantidad(linea.cantidad)} × ${linea.descripcion}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            Text(textos.precioCadaUno(quetzales(linea.precio))),
            if (widget.caja.codigos.seVen)
              for (final c in linea.codigos)
                CodigoDelProveedor(
                  c.codigo,
                  proveedor: widget.caja.codigos.proveedor(c.proveedorId),
                ),
          ],
        ),
      ),
      TextButton(onPressed: () => _quitar(linea), child: Text(textos.quitar)),
    ],
  );

  List<Widget> _deLaLinea(Textos textos, LineaDeEncargo? borrador) {
    const dinero = TextInputType.numberWithOptions(decimal: true);
    final sugerido = _sugerido;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Expanded(
            child: _campo(
              _cantidad,
              textos.cantidad,
              ayuda: '1',
              teclado: dinero,
              error: _cantidadMal ? textos.numeroInvalido : null,
            ),
          ),
          if (widget.caja.usuario?.esDueno ?? false)
            Expanded(
              child: _campo(
                _costo,
                textos.costoEstimado,
                ayuda: textos.costoAyuda,
                teclado: dinero,
                error: _costoMal ? textos.numeroInvalido : null,
              ),
            ),
        ],
      ),
      _campo(
        _precio,
        textos.precioAlCliente,
        ayuda: sugerido == null ? 'Q' : quetzales(sugerido),
        teclado: dinero,
        error: _precioMal ? textos.numeroInvalido : null,
        debajo: sugerido == null
            ? null
            : textos.sugerido(
                quetzales(sugerido),
                '${widget.caja.encargos.porcentaje}',
              ),
      ),
      if (_llevaCodigo) ...[
        CampoDeCodigo(
          controlador: _codigo,
          etiqueta: textos.codigoOpcional,
          habilitado: !_guardando,
          alCambiar: () => setState(() {}),
        ),
        if (_hayCodigo) ...[
          Text(
            textos.codigoDeQuien,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Opciones(
            opciones: [
              for (final p in widget.caja.codigos.proveedores) (p.id, p.nombre),
            ],
            elegida: _proveedorId,
            alElegir: (id) => setState(() => _proveedorId = id),
          ),
        ],
      ],
      if (_producto == null) ...[
        _campo(
          _enlace,
          textos.enlace,
          ayuda: 'https://',
          teclado: TextInputType.url,
          largo: 2000,
          error: _enlaceMal ? textos.errorEnlaceInvalido : null,
        ),
        if (_foto case final foto?) FotoEnPantalla(foto),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_foto != null)
              OutlinedButton(
                onPressed: () => setState(() => _foto = null),
                child: Text(textos.quitarFoto),
              )
            else ...[
              if (hayCamara)
                OutlinedButton.icon(
                  onPressed: () => _tomarFoto(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(textos.tomarFoto),
                ),
              OutlinedButton.icon(
                onPressed: () => _tomarFoto(ImageSource.gallery),
                icon: const Icon(Icons.image_outlined),
                label: Text(textos.elegirFoto),
              ),
            ],
          ],
        ),
      ],
      OutlinedButton(
        onPressed: borrador == null ? null : () => setState(_agregar),
        child: Text(textos.agregarOtraCosa),
      ),
    ];
  }

  Widget _campo(
    TextEditingController campo,
    String nombre, {
    String? ayuda,
    String? debajo,
    String? error,
    TextInputType? teclado,
    int? largo,
    VoidCallback? alCambiar,
  }) => TextField(
    controller: campo,
    enabled: !_guardando,
    keyboardType: teclado,
    maxLength: largo,
    onChanged: (_) => setState(() => alCambiar?.call()),
    decoration: InputDecoration(
      labelText: nombre,
      hintText: ayuda,
      helperText: debajo,
      errorText: error,
      counterText: '',
    ),
  );

  /// Hasta tres de las que coinciden con lo escrito: si coincide, nombre, dato y qué hacer al tocarla.
  Widget? _sugerencias(List<(bool, String, String, VoidCallback)> opciones) {
    final halladas = opciones.where((o) => o.$1).take(3).toList();
    if (halladas.isEmpty) return null;
    return Column(
      spacing: 4,
      children: [
        for (final (_, nombre, dato, alTocar) in halladas)
          ListTile(
            onTap: _guardando ? null : alTocar,
            dense: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            title: Text(nombre),
            trailing: Text(dato),
          ),
      ],
    );
  }
}
