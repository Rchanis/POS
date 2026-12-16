import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// "Consumidor Final", o "NIT 1234567-K · Ferretería X".
String textoReceptor(Textos t, Receptor receptor) =>
    receptor.esConsumidorFinal ? t.consumidorFinal : '${receptor.tipo} ${receptor.documento} · ${receptor.nombre}';

/// "Saldo al 15/12 6:40 AM: Q150.00" (o "Saldo a favor").
String textoSaldo(Textos t, ClienteCaja cliente) {
  final cuando = cliente.saldoAl == null ? '' : ' al ${formatoDiaYHora(cliente.saldoAl!)}';
  return cliente.saldo.esNegativo
      ? t.saldoAFavorAl(cuando, formatoQuetzales(-cliente.saldo))
      : t.saldoAl(cuando, formatoQuetzales(cliente.saldo));
}

/// Elegir a quién se le vende: un Cliente registrado (sin conexión), un NIT o CUI con nombre, o Consumidor Final.
class DialogoReceptor extends StatefulWidget {
  const DialogoReceptor({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoReceptor> createState() => _DialogoReceptorState();
}

class _DialogoReceptorState extends State<DialogoReceptor> {
  final _buscar = TextEditingController();
  final _documento = TextEditingController();
  final _nombre = TextEditingController();
  List<ClienteCaja> _clientes = const [];

  Future<void> _buscarClientes(String texto) async {
    final clientes = texto.trim().isEmpty ? const <ClienteCaja>[] : await widget.motor.buscarClientes(texto);
    if (mounted) setState(() => _clientes = clientes.take(6).toList());
  }

  void _usar(Receptor receptor, {ClienteCaja? cliente}) {
    if (cliente != null) {
      widget.motor.elegirCliente(cliente);
    } else {
      widget.motor
        ..elegirCliente(null)
        ..ponerReceptor(receptor);
    }
    Navigator.pop(context);
  }

  Future<void> _registrar() async {
    final cliente = await showDialog<ClienteCaja>(context: context, builder: (_) => DialogoNuevoCliente(motor: widget.motor));
    if (cliente != null && mounted) _usar(cliente.receptor, cliente: cliente);
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final documento = _documento.text.trim();
    final esCui = RegExp(r'^\d{13}$').hasMatch(documento);
    return AlertDialog(
      title: Text(t.aQuienSeLeVende),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton(onPressed: () => _usar(const Receptor.consumidorFinal()), child: Text(t.consumidorFinal)),
            const SizedBox(height: 12),
            TextField(
              controller: _buscar,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t.buscarCliente),
              onChanged: _buscarClientes,
            ),
            for (final c in _clientes)
              ListTile(
                title: Text(c.nombre),
                subtitle: Text([c.telefono, if (c.nitCui != null) c.nitCui!, if (c.puedeFiar) textoSaldo(t, c)].join(' · ')),
                onTap: () => _usar(c.receptor, cliente: c),
              ),
            TextButton.icon(onPressed: _registrar, icon: const Icon(Icons.person_add_alt), label: Text(t.nuevoCliente)),
            const Divider(),
            TextField(controller: _documento, decoration: InputDecoration(labelText: t.nitOCui), onChanged: (_) => setState(() {})),
            TextField(controller: _nombre, decoration: InputDecoration(labelText: t.nombre), onChanged: (_) => setState(() {})),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(
          onPressed: documento.isEmpty || _nombre.text.trim().isEmpty
              ? null
              : () => _usar(esCui ? Receptor.cui(documento, _nombre.text) : Receptor.nit(documento, _nombre.text)),
          child: Text(t.usar),
        ),
      ],
    );
  }
}

/// Registrar un Cliente: nombre y teléfono obligatorios; NIT o CUI y nota opcionales. Pide conexión.
class DialogoNuevoCliente extends StatefulWidget {
  const DialogoNuevoCliente({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoNuevoCliente> createState() => _DialogoNuevoClienteState();
}

class _DialogoNuevoClienteState extends State<DialogoNuevoCliente> {
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  final _nitCui = TextEditingController();
  final _nota = TextEditingController();
  String? _error;

  Future<void> _guardar({bool aunqueSeRepita = false}) async {
    final t = Textos.of(context);
    try {
      final cliente = await widget.motor.registrarCliente(
        nombre: _nombre.text.trim(),
        telefono: _telefono.text.trim(),
        nitCui: _nitCui.text.trim().isEmpty ? null : _nitCui.text.trim(),
        nota: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
        aunqueSeRepita: aunqueSeRepita,
      );
      if (mounted) Navigator.pop(context, cliente);
    } on TelefonoRepetido catch (e) {
      if (!mounted) return;
      final esElMismo = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(t.telefonoRepetido(e.existente.nombre)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.noEsOtro)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.siEsElMismo)),
          ],
        ),
      );
      if (esElMismo == null || !mounted) return;
      if (esElMismo) {
        Navigator.pop(context, e.existente);
      } else {
        await _guardar(aunqueSeRepita: true);
      }
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(t.nuevoCliente),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _nombre, autofocus: true, decoration: InputDecoration(labelText: t.nombre)),
        TextField(controller: _telefono, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t.telefono)),
        TextField(controller: _nitCui, decoration: InputDecoration(labelText: t.nitOCuiOpcional)),
        TextField(controller: _nota, decoration: InputDecoration(labelText: t.notaOpcional)),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardar, child: Text(t.guardar)),
      ],
    );
  }
}
