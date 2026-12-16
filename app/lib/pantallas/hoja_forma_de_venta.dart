import 'package:material_ui/material_ui.dart';

import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// Lo que el Cajero eligió en la hoja: una forma de venta y su Cantidad, o un monto (venta por monto).
class SeleccionDeForma {
  const SeleccionDeForma.cantidad(this.forma, Cantidad this.cantidad) : monto = null;
  const SeleccionDeForma.monto(this.forma, Dinero this.monto) : cantidad = null;

  final FormaDeVenta forma;
  final Cantidad? cantidad;
  final Dinero? monto;
}

enum _Modo { cantidad, monto }

/// Hoja para vender un Producto con Presentaciones o en una unidad con decimales: se elige la forma
/// (por metro o pieza de 6 m) y se escribe la Cantidad con teclado numérico. En unidades con decimales
/// se cambia entre Cantidad y Monto (Q).
class HojaFormaDeVenta extends StatefulWidget {
  const HojaFormaDeVenta({super.key, required this.producto, required this.alConfirmar});

  final Producto producto;
  final void Function(SeleccionDeForma) alConfirmar;

  @override
  State<HojaFormaDeVenta> createState() => _HojaFormaDeVentaState();
}

class _HojaFormaDeVentaState extends State<HojaFormaDeVenta> {
  late FormaDeVenta _forma = widget.producto.formasDeVenta.first;
  _Modo _modo = _Modo.cantidad;
  String _texto = '';

  int get _decimalesPermitidos => _modo == _Modo.monto ? 2 : _forma.unidad.decimales;

  void _tecla(String tecla) {
    setState(() {
      if (tecla == '⌫') {
        if (_texto.isNotEmpty) _texto = _texto.substring(0, _texto.length - 1);
        return;
      }
      final nuevo = _texto + tecla;
      // El teclado acepta solo los decimales permitidos.
      final partes = nuevo.split('.');
      if (partes.length > 2) return;
      if (partes.length == 2 && (_decimalesPermitidos == 0 || partes[1].length > _decimalesPermitidos)) return;
      _texto = nuevo == '.' ? '0.' : nuevo;
    });
  }

  Cantidad? get _cantidad => _modo == _Modo.cantidad
      ? Medidas.leerCantidad(_texto, _forma.unidad)
      : (_monto == null ? null : Medidas.cantidadPorMonto(_monto!, _forma.precio, _forma.unidad));

  Dinero? get _monto => _modo == _Modo.monto ? Dinero.leer(_texto) : null;

  bool get _valido {
    final cantidad = _cantidad;
    return cantidad != null && !cantidad.esCero && (_modo == _Modo.cantidad || !(_monto?.esCero ?? true));
  }

  void _confirmar() {
    if (!_valido) return;
    widget.alConfirmar(
        _modo == _Modo.monto ? SeleccionDeForma.monto(_forma, _monto!) : SeleccionDeForma.cantidad(_forma, _cantidad!));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final formas = widget.producto.formasDeVenta;
    final cantidad = _cantidad;
    final resultado = switch (_modo) {
      _Modo.cantidad when cantidad != null => '= ${formatoQuetzales(Precio.totalLinea(cantidad, _forma.precio))}',
      _Modo.monto when cantidad != null => '= ${Medidas.formato(cantidad, _forma.unidad)}',
      _ => '',
    };
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.producto.nombre, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final (i, f) in formas.indexed)
            ChoiceChip(
              key: Key('forma-$i'),
              label: Text('${f.nombrePropio ?? t.porUnidad(f.unidad.nombre)} · ${formatoQuetzales(f.precio)}'),
              selected: f == _forma,
              onSelected: (_) => setState(() {
                _forma = f;
                _texto = '';
                if (f.unidad.decimales == 0) _modo = _Modo.cantidad;
              }),
            ),
        ]),
        if (_forma.unidad.decimales > 0) ...[
          const SizedBox(height: 8),
          SegmentedButton<_Modo>(
            segments: [
              ButtonSegment(value: _Modo.cantidad, label: Text(t.cantidad, key: const Key('modo-cantidad'))),
              ButtonSegment(value: _Modo.monto, label: Text(t.montoQ, key: const Key('modo-monto'))),
            ],
            selected: {_modo},
            onSelectionChanged: (s) => setState(() {
              _modo = s.single;
              _texto = '';
            }),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          _modo == _Modo.monto ? 'Q${_texto.isEmpty ? '0' : _texto}' : '${_texto.isEmpty ? '0' : _texto} ${_forma.unidad.codigo}',
          key: const Key('valor'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        Text(resultado, key: const Key('resultado'), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        for (final fila in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['.', '0', '⌫'],
        ])
          Row(children: [
            for (final tecla in fila)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: OutlinedButton(
                    key: Key('tecla-$tecla'),
                    onPressed: tecla == '.' && _decimalesPermitidos == 0 ? null : () => _tecla(tecla),
                    child: Text(tecla, style: const TextStyle(fontSize: 20)),
                  ),
                ),
              ),
          ]),
        const SizedBox(height: 8),
        FilledButton(key: const Key('agregar'), onPressed: _valido ? _confirmar : null, child: Text(t.agregar)),
      ]),
    );
  }
}
