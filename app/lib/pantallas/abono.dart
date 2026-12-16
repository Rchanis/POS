import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'compartir_ticket.dart';
import 'receptor.dart';

/// Abono a la cuenta de un Cliente: monto y método. Funciona sin conexión; al terminar se comparte su Ticket.
class DialogoAbono extends StatefulWidget {
  const DialogoAbono({super.key, required this.motor, this.cliente});

  final MotorCaja motor;
  final ClienteCaja? cliente;

  @override
  State<DialogoAbono> createState() => _DialogoAbonoState();
}

class _DialogoAbonoState extends State<DialogoAbono> {
  late ClienteCaja? _cliente = widget.cliente;
  final _monto = TextEditingController();
  List<ClienteCaja> _encontrados = const [];
  List<MetodoPago> _metodos = const [];
  String _metodo = Pago.metodoEfectivo;
  Abono? _hecho;
  String? _error;
  bool _abonando = false;

  @override
  void initState() {
    super.initState();
    widget.motor.metodosDePago().then((metodos) {
      if (mounted) setState(() => _metodos = [for (final m in metodos) if (m.nombre != Pago.metodoFiado) m]);
    });
  }

  Future<void> _buscar(String texto) async {
    final clientes = texto.trim().isEmpty ? const <ClienteCaja>[] : await widget.motor.buscarClientes(texto);
    if (mounted) setState(() => _encontrados = clientes.take(6).toList());
  }

  Future<void> _abonar() async {
    final t = Textos.of(context);
    final cliente = _cliente;
    final monto = Dinero.leer(_monto.text);
    if (cliente == null) return;
    if (monto == null) {
      setState(() => _error = t.montoInvalido);
      return;
    }
    setState(() => _abonando = true);
    try {
      final abono = await widget.motor.abonar(cliente, monto, _metodo);
      setState(() => _hecho = abono);
    } on AbonoMayorQueSaldo catch (e) {
      setState(() => _error = t.abonoMayorQueSaldo(formatoQuetzales(e.saldo)));
    } on MontoInvalido {
      setState(() => _error = t.montoInvalido);
    } on SinTurnoAbierto {
      setState(() => _error = t.sinTurno);
    } on PagoInvalido catch (e) {
      setState(() => _error = e.motivo);
    } finally {
      if (mounted) setState(() => _abonando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    if (_hecho case final abono?) {
      return AlertDialog(
        title: Text(t.abonoNumero(abono.numero)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${abono.clienteNombre} · ${formatoQuetzales(abono.monto)}'),
          Text(abono.saldoNuevo.esNegativo
              ? '${t.saldoAFavor}: ${formatoQuetzales(-abono.saldoNuevo)}'
              : '${t.saldoNuevo}: ${formatoQuetzales(abono.saldoNuevo)}'),
          const SizedBox(height: 12),
          BotonesCompartirTicket.deAbono(motor: widget.motor, abono: abono),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(context, abono), child: Text(t.listo))],
      );
    }
    final cliente = _cliente;
    return AlertDialog(
      title: Text(t.abono),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (cliente == null) ...[
              TextField(
                autofocus: true,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t.buscarCliente),
                onChanged: _buscar,
              ),
              for (final c in _encontrados)
                ListTile(title: Text(c.nombre), subtitle: Text(textoSaldo(t, c)), onTap: () => setState(() => _cliente = c)),
            ] else ...[
              ListTile(
                title: Text(cliente.nombre),
                subtitle: Text(textoSaldo(t, cliente)),
                trailing: widget.cliente == null
                    ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _cliente = null))
                    : null,
              ),
              TextField(
                controller: _monto,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t.monto, prefixText: 'Q'),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _metodo,
                decoration: InputDecoration(labelText: t.metodo),
                items: [
                  for (final m in _metodos.isEmpty ? [const MetodoPago(nombre: Pago.metodoEfectivo, encendido: true, pideComprobante: false)] : _metodos)
                    DropdownMenuItem(value: m.nombre, child: Text(m.nombre)),
                ],
                onChanged: (v) => setState(() => _metodo = v ?? Pago.metodoEfectivo),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: cliente == null || _abonando ? null : _abonar, child: Text(t.abonar)),
      ],
    );
  }
}
