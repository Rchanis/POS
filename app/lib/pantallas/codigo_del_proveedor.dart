import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../caja/codigos_del_proveedor.dart';
import '../caja/lista_de_compras.dart';
import '../textos/textos.dart';
import 'confirmar_precio.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';

/// El único lugar donde se muestra un Código del proveedor. Al tocarlo se copia tal cual, y lo dice ahí mismo porque
/// una hoja taparía un aviso abajo. Quien lo usa ya sabe que se puede ver: lo toma de la Caja, que no lo da si no.
class CodigoDelProveedor extends StatefulWidget {
  const CodigoDelProveedor(this.codigo, {super.key, this.proveedor});

  final String codigo;

  /// Si alrededor no se dice de quién es.
  final Proveedor? proveedor;

  @override
  State<CodigoDelProveedor> createState() => _CodigoDelProveedorState();
}

class _CodigoDelProveedorState extends State<CodigoDelProveedor> {
  Timer? _copiado;

  @override
  void didUpdateWidget(CodigoDelProveedor anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.codigo != widget.codigo) _olvidar();
  }

  @override
  void dispose() {
    _copiado?.cancel();
    super.dispose();
  }

  void _olvidar() {
    _copiado?.cancel();
    _copiado = null;
  }

  Future<void> _copiar() async {
    final codigo = widget.codigo;
    await Clipboard.setData(ClipboardData(text: codigo));
    if (!mounted || codigo != widget.codigo) return;
    setState(() {
      _copiado?.cancel();
      _copiado = Timer(const Duration(seconds: 3), () => setState(_olvidar));
    });
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final colores = Theme.of(context).colorScheme;
    TextStyle accion(Color color) =>
        TextStyle(color: color, fontWeight: FontWeight.w600);
    return OutlinedButton(
      onPressed: _copiar,
      style: OutlinedButton.styleFrom(
        foregroundColor: colores.onSurface,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      child: Wrap(
        spacing: 6,
        children: [
          Text.rich(
            TextSpan(
              text: switch (widget.proveedor) {
                final de? => '${textos.codigoEn(de.nombre)} ',
                null => '${textos.codigo} ',
              },
              children: [
                TextSpan(
                  text: widget.codigo,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          // Guarda el lugar de la palabra más larga, para que al copiar no se mueva la lista.
          IndexedStack(
            index: _copiado == null ? 0 : 1,
            children: [
              Text(textos.copiar, style: accion(colores.primary)),
              Text(textos.copiado, style: accion(colores.tertiary)),
            ],
          ),
        ],
      ),
    );
  }
}

/// El código de una cosa en un Proveedor, con sus botones para ponerlo o cambiarlo, buscarlo y confirmar el precio.
/// Nada si no se pueden ver.
class CodigoEditable extends StatelessWidget {
  const CodigoEditable({
    super.key,
    required this.caja,
    required this.cosa,
    required this.proveedorId,
  });

  final Caja caja;
  final Cosa cosa;
  final String? proveedorId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: caja, // también se usa dentro de una hoja
    builder: (context, _) {
      final proveedor = proveedorId == null
          ? null
          : caja.codigos.proveedor(proveedorId!);
      if (proveedor == null) return const SizedBox.shrink();
      final textos = Textos.of(context);
      final codigo = caja.codigos.en(cosa, proveedor.id);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CodigoYPrecio(caja: caja, cosa: cosa, proveedorId: proveedor.id),
          Wrap(
            children: [
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => abrirHoja<void>(
                  context,
                  caja,
                  _PonerCodigo(caja: caja, cosa: cosa, proveedor: proveedor),
                ),
                child: Text(
                  codigo == null ? textos.agregarCodigo : textos.cambiarCodigo,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => abrirHoja<void>(
                  context,
                  caja,
                  ConfirmarPrecio(caja: caja, cosa: cosa, proveedor: proveedor),
                ),
                child: Text(textos.confirmarPrecio),
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// Pide conexión.
class _PonerCodigo extends StatefulWidget {
  const _PonerCodigo({
    required this.caja,
    required this.cosa,
    required this.proveedor,
  });

  final Caja caja;
  final Cosa cosa;
  final Proveedor proveedor;

  @override
  State<_PonerCodigo> createState() => _PonerCodigoState();
}

class _PonerCodigoState extends State<_PonerCodigo> {
  CodigosDeCaja get _codigos => widget.caja.codigos;

  late final _guardado = _codigos.en(widget.cosa, widget.proveedor.id) ?? '';
  late final _propuesto = _codigos.propuesto(widget.cosa, widget.proveedor.id);
  late final _escrito = TextEditingController(
    text: _propuesto?.codigo ?? _guardado,
  );
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _escrito.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await _codigos.guardar(widget.cosa, widget.proveedor.id, _escrito.text);
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = textoDeError(Textos.of(context), error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final escrito = _escrito.text.trim();
    final propuesto = _propuesto;
    final otro = escrito.isEmpty
        ? null
        : _codigos.otroCon(widget.cosa, widget.proveedor.id, escrito);
    return Hoja(
      titulo: textos.codigoEn(widget.proveedor.nombre),
      ocupada: _guardando,
      error: _error,
      pie: BotonDePie(
        texto: escrito.isEmpty && _guardado.isNotEmpty
            ? textos.quitarCodigo
            : textos.guardarCodigo,
        alTocar: escrito == _guardado || _guardando ? null : _guardar,
      ),
      contenido: [
        CampoDeCodigo(
          controlador: _escrito,
          etiqueta: textos.codigo,
          habilitado: !_guardando,
          enfocar: true,
          alCambiar: () => setState(() {}),
        ),
        if (propuesto != null && escrito == propuesto.codigo)
          Text(
            textos.codigoPropuesto(
              _codigos.proveedor(propuesto.proveedorId)?.nombre ?? '',
            ),
          ),
        if (otro != null) Franja(textos.codigoRepetido(otro.nombre)),
      ],
    );
  }
}

/// Donde se escribe un código: sin corregirlo ni suponer que son números.
class CampoDeCodigo extends StatelessWidget {
  const CampoDeCodigo({
    super.key,
    required this.controlador,
    required this.etiqueta,
    required this.alCambiar,
    this.habilitado = true,
    this.enfocar = false,
  });

  final TextEditingController controlador;
  final String etiqueta;
  final VoidCallback alCambiar;
  final bool habilitado;
  final bool enfocar;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controlador,
    enabled: habilitado,
    autofocus: enfocar,
    maxLength: CodigoEnProveedor.largo,
    autocorrect: false,
    enableSuggestions: false,
    onChanged: (_) => alCambiar(),
    decoration: InputDecoration(
      labelText: etiqueta,
      hintText: Textos.of(context).costoAyuda,
      counterText: '',
    ),
  );
}
