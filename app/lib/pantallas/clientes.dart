import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../l10n/textos.dart';
import 'fiados.dart';
import 'productos.dart';

/// Los Clientes del Negocio. Solo el Dueño activa "Puede fiar". Pide conexión.
class PantallaClientes extends StatefulWidget {
  const PantallaClientes({super.key, required this.api, this.negocio = ''});

  final ApiPos api;
  final String negocio;

  @override
  State<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends State<PantallaClientes> {
  late Future<List<Map<String, Object?>>> _clientes = _cargar();
  bool? _bloquea;

  @override
  void initState() {
    super.initState();
    widget.api.get('').then((n) {
      if (mounted) setState(() => _bloquea = (n as Map<String, Object?>)['limiteFiadoBloquea'] as bool? ?? false);
    }, onError: (_) {});
  }

  Future<void> _cambiarBloqueo(bool valor) async {
    final t = Textos.of(context);
    try {
      await widget.api.put('/ajustes', {'limiteFiadoBloquea': valor});
      setState(() => _bloquea = valor);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _quitar(Map<String, Object?> cliente) async {
    final t = Textos.of(context);
    final seguro = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(t.quitarClienteConfirmar(cliente['nombre'] as String)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.quitarCliente)),
        ],
      ),
    );
    if (seguro != true) return;
    try {
      await widget.api.delete('/clientes/${cliente['id']}');
      setState(() => _clientes = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _ponerLimite(Map<String, Object?> cliente) async {
    final t = Textos.of(context);
    final actual = cliente['limiteFiado'] as num?;
    final campo = TextEditingController(text: actual?.toStringAsFixed(2) ?? '');
    final limite = await showDialog<(double?,)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${t.limiteFiado}: ${cliente['nombre']}'),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: 'Q', hintText: t.sinLimite),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, (double.tryParse(campo.text.trim()),)), child: Text(t.guardar)),
        ],
      ),
    );
    if (limite == null) return;
    try {
      await widget.api.put('/clientes/${cliente['id']}/limite', {'limite': limite.$1});
      setState(() => _clientes = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<List<Map<String, Object?>>> _cargar() async =>
      (await widget.api.get('/clientes') as List<Object?>).cast<Map<String, Object?>>();

  Future<void> _puedeFiar(Map<String, Object?> cliente, bool valor) async {
    final t = Textos.of(context);
    try {
      await widget.api.put('/clientes/${cliente['id']}/puede-fiar', {'puedeFiar': valor});
      setState(() => _clientes = _cargar());
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.clientes)),
      body: FutureBuilder(
        future: _clientes,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final clientes = estado.data;
          if (clientes == null) return const Center(child: CircularProgressIndicator());
          return ListView(children: [
            if (_bloquea case final bloquea?)
              SwitchListTile(
                value: bloquea,
                title: Text(t.limiteFiadoBloquea),
                subtitle: Text(t.limiteFiadoBloqueaDetalle),
                onChanged: _cambiarBloqueo,
              ),
            for (final c in clientes)
              ListTile(
                title: Text(c['nombre'] as String),
                subtitle: Text([
                  c['telefono'],
                  'Q${((c['saldo'] as num?) ?? 0).toStringAsFixed(2)}',
                  '${t.limiteFiado}: ${(c['limiteFiado'] as num?) == null ? t.sinLimite : 'Q${(c['limiteFiado'] as num).toStringAsFixed(2)}'}',
                ].join(' · ')),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => PantallaEstadoDeCuenta(
                    api: widget.api,
                    negocio: widget.negocio,
                    clienteId: c['id'] as String,
                    cliente: c['nombre'] as String,
                  ),
                )),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(t.puedeFiar),
                  Switch(value: c['puedeFiar'] == true, onChanged: (v) => _puedeFiar(c, v)),
                  PopupMenuButton<String>(
                    onSelected: (opcion) => opcion == 'limite' ? _ponerLimite(c) : _quitar(c),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'limite', child: Text(t.limiteFiado)),
                      PopupMenuItem(value: 'quitar', child: Text(t.quitarCliente)),
                    ],
                  ),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}
