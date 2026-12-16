import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'anular_venta.dart';
import 'devolucion.dart';
import 'productos.dart';

/// Una Venta de otro Turno o de otra Caja, por su número (o escaneando el código del Ticket) o por Cliente.
/// Pide conexión. El Cajero la ve sin Costo: la API no se lo manda. Desde aquí se anula.
class DialogoBuscarVenta extends StatefulWidget {
  const DialogoBuscarVenta({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoBuscarVenta> createState() => _DialogoBuscarVentaState();
}

class _DialogoBuscarVentaState extends State<DialogoBuscarVenta> {
  final _numero = TextEditingController();
  Venta? _venta;
  List<ClienteCaja> _clientes = const [];
  List<Venta>? _delCliente;
  String? _error;

  Future<void> _buscar() async {
    final t = Textos.of(context);
    final texto = _numero.text.trim();
    if (texto.isEmpty) return;
    // Un número de Ticket ("C1-0001") se busca directo; otro texto busca Clientes.
    if (!RegExp(r'^[A-Za-z0-9]+-\d+$').hasMatch(texto)) {
      final clientes = await widget.motor.buscarClientes(texto);
      setState(() {
        _clientes = clientes.take(6).toList();
        _venta = null;
        _delCliente = null;
        _error = clientes.isEmpty ? t.sinResultados : null;
      });
      return;
    }
    try {
      final venta = await widget.motor.api.get('/ventas/numero/${Uri.encodeComponent(texto.toUpperCase())}') as Map<String, Object?>;
      setState(() {
        _venta = Venta(venta);
        _clientes = const [];
        _delCliente = null;
        _error = null;
      });
    } catch (e) {
      setState(() {
        _venta = null;
        _error = mensajeDeError(t, e);
      });
    }
  }

  Future<void> _ventasDe(ClienteCaja cliente) async {
    final t = Textos.of(context);
    try {
      final lista = await widget.motor.api.get('/ventas/cliente/${cliente.id}') as List<Object?>;
      setState(() {
        _delCliente = [for (final v in lista.cast<Map<String, Object?>>()) Venta(v)];
        _clientes = const [];
        _error = null;
      });
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    }
  }

  Future<void> _anular(Venta venta) async {
    final anulada = await anularVenta(context, widget.motor, venta);
    if (anulada != null && mounted) setState(() => _venta = anulada);
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final venta = _venta;
    final delCliente = _delCliente;
    return AlertDialog(
      title: Text(t.buscarVentaPorNumero),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _numero,
              autofocus: true,
              decoration: InputDecoration(hintText: t.numeroOCliente, prefixIcon: const Icon(Icons.qr_code_scanner)),
              onSubmitted: (_) => _buscar(),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!)),
            for (final c in _clientes) ListTile(title: Text(c.nombre), subtitle: Text(c.telefono), onTap: () => _ventasDe(c)),
            if (delCliente != null)
              for (final v in delCliente)
                ListTile(
                  title: Text('${v.numero} · ${formatoQuetzales(v.total)}'),
                  subtitle: Text('${formatoDiaYHora(v.fechaHora)}${v.estado == 'anulada' ? ' · ${t.anulada}' : ''}'),
                  onTap: () => setState(() {
                    _venta = v;
                    _delCliente = null;
                  }),
                ),
            if (venta != null) ...[
              const SizedBox(height: 12),
              Text('${venta.numero} · ${formatoDiaYHora(venta.fechaHora)}'),
              Text('${venta.aJson()['usuarioNombre']}${venta.estado == 'anulada' ? ' · ${t.anulada}' : ''}'),
              const Divider(),
              for (final l in (venta.aJson()['lineas'] as List<Object?>).cast<Map<String, Object?>>())
                Text('${l['cantidad']} ${l['unidad']} ${l['descripcion']} · Q${(l['total'] as num).toStringAsFixed(2)}'),
              const Divider(),
              Text('${t.total}: ${formatoQuetzales(venta.total)}', style: Theme.of(context).textTheme.titleMedium),
              if (venta.estado != 'anulada')
                Wrap(alignment: WrapAlignment.end, children: [
                  TextButton.icon(
                    onPressed: () => devolverVenta(context, widget.motor, venta),
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: Text(t.devolver),
                  ),
                  TextButton.icon(
                    onPressed: () => _anular(venta),
                    icon: const Icon(Icons.block),
                    label: Text(t.anularVenta),
                  ),
                ]),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cerrar)),
        FilledButton(onPressed: _buscar, child: Text(t.buscar)),
      ],
    );
  }
}
