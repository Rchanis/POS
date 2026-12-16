import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Los Clientes del Negocio. Solo el Dueño activa "Puede fiar". Pide conexión.
class PantallaClientes extends StatefulWidget {
  const PantallaClientes({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends State<PantallaClientes> {
  late Future<List<Map<String, Object?>>> _clientes = _cargar();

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
            for (final c in clientes)
              SwitchListTile(
                value: c['puedeFiar'] == true,
                title: Text(c['nombre'] as String),
                subtitle: Text('${c['telefono']} · ${t.puedeFiar} · Q${((c['saldo'] as num?) ?? 0).toStringAsFixed(2)}'),
                onChanged: (v) => _puedeFiar(c, v),
              ),
          ]);
        },
      ),
    );
  }
}
