import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'autorizacion.dart';
import 'compartir_ticket.dart';
import 'productos.dart';

/// Devolución total o parcial de una Venta: Cantidad y destino por línea, y por dónde sale el dinero.
Future<Devolucion?> devolverVenta(BuildContext context, MotorCaja motor, Venta venta) =>
    showDialog<Devolucion>(context: context, builder: (_) => _DialogoDevolucion(motor: motor, venta: venta));

class _DialogoDevolucion extends StatefulWidget {
  const _DialogoDevolucion({required this.motor, required this.venta});

  final MotorCaja motor;
  final Venta venta;

  @override
  State<_DialogoDevolucion> createState() => _DialogoDevolucionState();
}

class _DialogoDevolucionState extends State<_DialogoDevolucion> {
  late final List<Map<String, Object?>> _lineas = (widget.venta.aJson()['lineas'] as List<Object?>).cast<Map<String, Object?>>();
  late final _cantidades = [for (final _ in _lineas) TextEditingController()];
  late final _destinos = [for (final _ in _lineas) DestinoDevolucion.existencias];
  late final List<String> _metodos = {
    for (final p in widget.venta.pagos)
      if (p.metodo != Pago.metodoFiado) p.metodo,
    Pago.metodoEfectivo,
  }.toList();
  late String _metodo = _metodos.first;
  bool _tardia = false;
  bool _devolviendo = false;
  String? _error;
  Devolucion? _hecha;

  @override
  void initState() {
    super.initState();
    widget.motor.devolucionTardia(widget.venta).then((tardia) {
      if (mounted) setState(() => _tardia = tardia);
    });
  }

  Future<void> _devolver() async {
    final t = Textos.of(context);
    final pedidas = <LineaADevolver>[];
    for (var i = 0; i < _lineas.length; i++) {
      final texto = _cantidades[i].text.trim();
      if (texto.isEmpty) continue;
      final numero = double.tryParse(texto.replaceAll(',', '.'));
      if (numero == null || numero <= 0) {
        setState(() => _error = t.cantidadInvalida);
        return;
      }
      pedidas.add(LineaADevolver(indice: i, cantidad: Cantidad.deNumero(numero), destino: _destinos[i]));
    }
    if (pedidas.isEmpty) {
      setState(() => _error = t.eligeQueDevolver);
      return;
    }
    final autorizacion = await pedirAutorizacion(context, widget.motor, accion: t.devolucion);
    if (autorizacion == null || !mounted) return;
    setState(() => _devolviendo = true);
    try {
      final hecha = await widget.motor.devolver(widget.venta, pedidas, _metodo, autorizacion);
      setState(() => _hecha = hecha);
    } on SinConexion {
      setState(() => _error = t.devolverPideConexion);
    } on SinTurnoAbierto {
      setState(() => _error = t.sinTurno);
    } on ErrorApi catch (e) {
      setState(() => _error = e.estado == 404 ? t.ventaSinSubir : mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _devolviendo = false);
    }
  }

  String _nombreDestino(Textos t, DestinoDevolucion d) => switch (d) {
        DestinoDevolucion.existencias => t.regresaAExistencias,
        DestinoDevolucion.merma => t.merma,
        DestinoDevolucion.vencido => t.vencido,
        DestinoDevolucion.dano => t.dano,
      };

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    if (_hecha case final hecha?) {
      return AlertDialog(
        title: Text(t.devolucionDe(hecha.ventaNumero)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${formatoQuetzales(hecha.dinero)} · ${hecha.metodo}', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          BotonesCompartirTicket.deDevolucion(motor: widget.motor, devolucion: hecha),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(context, hecha), child: Text(t.listo))],
      );
    }
    return AlertDialog(
      title: Text(t.devolucionDe(widget.venta.numero)),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_tardia) Text(t.devolucionTardia, style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
            for (var i = 0; i < _lineas.length; i++) ...[
              Text('${_lineas[i]['cantidad']} ${_lineas[i]['unidad']} ${_lineas[i]['descripcion']} · '
                  '${formatoQuetzales(Dinero.deQuetzales(_lineas[i]['total'] as num))}'),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _cantidades[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: t.cantidadADevolver, suffixText: _lineas[i]['unidad'] as String),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<DestinoDevolucion>(
                  value: _destinos[i],
                  items: [
                    for (final d in DestinoDevolucion.values) DropdownMenuItem(value: d, child: Text(_nombreDestino(t, d))),
                  ],
                  onChanged: (d) => setState(() => _destinos[i] = d ?? DestinoDevolucion.existencias),
                ),
              ]),
              const SizedBox(height: 8),
            ],
            DropdownButtonFormField<String>(
              initialValue: _metodo,
              decoration: InputDecoration(labelText: t.elDineroSalePor),
              items: [for (final m in _metodos) DropdownMenuItem(value: m, child: Text(m))],
              onChanged: (m) => setState(() => _metodo = m ?? _metodos.first),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _devolviendo ? null : _devolver, child: Text(t.devolver)),
      ],
    );
  }
}
