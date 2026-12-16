import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'compartir_ticket.dart';

/// "Cuadra", "Faltante Q12.50" o "Sobrante Q5.00".
String textoResultadoCorte(Textos t, Corte corte) => switch (corte.resultado) {
      ResultadoCorte.cuadra => t.cuadra,
      ResultadoCorte.faltante => t.faltante(formatoQuetzales(-corte.diferencia)),
      ResultadoCorte.sobrante => t.sobrante(formatoQuetzales(corte.diferencia)),
    };

/// Entrada o Salida de efectivo con monto y motivo.
class DialogoMovimiento extends StatefulWidget {
  const DialogoMovimiento({super.key, required this.motor, required this.tipo});

  final MotorCaja motor;
  final TipoMovimiento tipo;

  @override
  State<DialogoMovimiento> createState() => _DialogoMovimientoState();
}

class _DialogoMovimientoState extends State<DialogoMovimiento> {
  final _monto = TextEditingController();
  final _motivo = TextEditingController();
  String? _error;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final monto = Dinero.leer(_monto.text);
    try {
      if (monto == null) throw const MontoInvalido();
      await widget.motor.registrarMovimientoEfectivo(widget.tipo, monto, _motivo.text);
      if (mounted) Navigator.pop(context, true);
    } on MontoInvalido {
      setState(() => _error = t.montoInvalido);
    } on FaltaMotivo {
      setState(() => _error = t.faltaMotivo);
    } on SinTurnoAbierto {
      setState(() => _error = t.sinTurno);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(widget.tipo == TipoMovimiento.entrada ? t.entradaDeEfectivo : t.salidaDeEfectivo),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: _monto,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.monto, prefixText: 'Q'),
        ),
        TextField(controller: _motivo, decoration: InputDecoration(labelText: t.motivo)),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardar, child: Text(t.guardar)),
      ],
    );
  }
}

/// Corte de caja a ciegas: un solo total contado, sin mostrar el esperado antes de guardar.
class DialogoCorte extends StatefulWidget {
  const DialogoCorte({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoCorte> createState() => _DialogoCorteState();
}

class _DialogoCorteState extends State<DialogoCorte> {
  final _contado = TextEditingController();
  final _seQueda = TextEditingController();
  Corte? _corte;
  String? _error;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final contado = Dinero.leer(_contado.text);
    final seQueda = _seQueda.text.trim().isEmpty ? Dinero.cero : Dinero.leer(_seQueda.text);
    try {
      if (contado == null || seQueda == null) throw const MontoInvalido();
      final corte = await widget.motor.cortar(contado: contado, seQueda: seQueda);
      setState(() => _corte = corte);
    } on MontoInvalido {
      setState(() => _error = t.montoInvalido);
    } on SinTurnoAbierto {
      setState(() => _error = t.sinTurno);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final corte = _corte;
    if (corte != null) {
      return AlertDialog(
        title: Text(t.corteDeCaja),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(textoResultadoCorte(t, corte), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          for (final m in corte.porMetodo) Text(t.porMetodo(m.metodo, formatoQuetzales(m.total), m.operaciones)),
          if (corte.abonosDeFiado.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(t.abonosDeFiado, style: Theme.of(context).textTheme.titleSmall),
            for (final m in corte.abonosDeFiado) Text(t.porMetodo(m.metodo, formatoQuetzales(m.total), m.operaciones)),
          ],
          if (corte.devoluciones.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(t.devoluciones, style: Theme.of(context).textTheme.titleSmall),
            for (final m in corte.devoluciones) Text(t.porMetodo(m.metodo, formatoQuetzales(m.total), m.operaciones)),
          ],
          if (!corte.vendidoAlFiado.esCero) Text(t.vendidoAlFiado(formatoQuetzales(corte.vendidoAlFiado))),
          if (corte.ventasConComprobantePendiente.isNotEmpty)
            Text(t.comprobantesPendientes(corte.ventasConComprobantePendiente.join(', ')),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (corte.porCajero.length > 1) ...[
            const SizedBox(height: 8),
            Text(t.porCajero, style: Theme.of(context).textTheme.titleSmall),
            for (final c in corte.porCajero) Text('${c.nombre}: ${c.ventas} · ${formatoQuetzales(c.total)}'),
          ],
          const SizedBox(height: 12),
          BotonesCompartirTicket.deCorte(motor: widget.motor, corte: corte),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(context, corte), child: Text(t.listo))],
      );
    }
    return AlertDialog(
      title: Text(t.corteDeCaja),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.corteInstrucciones),
        TextField(
          controller: _contado,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.efectivoContado, prefixText: 'Q'),
        ),
        TextField(
          controller: _seQueda,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.seQuedaEnCaja, prefixText: 'Q'),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardar, child: Text(t.guardarCorte)),
      ],
    );
  }
}
