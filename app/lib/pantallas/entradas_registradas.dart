import 'package:material_ui/material_ui.dart';

import '../catalogo/inventario_remoto.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Las Entradas recientes. El Dueño completa el Costo de las que registró un Cajero y anula una Entrada entera.
class PantallaEntradasRegistradas extends StatefulWidget {
  const PantallaEntradasRegistradas({super.key, required this.inventario});

  final InventarioRemoto inventario;

  @override
  State<PantallaEntradasRegistradas> createState() => _PantallaEntradasRegistradasState();
}

class _PantallaEntradasRegistradasState extends State<PantallaEntradasRegistradas> {
  late Future<List<EntradaRegistrada>> _entradas = widget.inventario.entradas();

  void _recargar() => setState(() => _entradas = widget.inventario.entradas());

  Future<void> _completar(EntradaRegistrada entrada) async {
    final margenes = await showDialog<List<MargenDeLinea>>(
      context: context,
      builder: (_) => _DialogoCompletarCosto(entrada: entrada, inventario: widget.inventario),
    );
    if (margenes == null || !mounted) return;
    _recargar();
    await showDialog<void>(context: context, builder: (_) => _DialogoMargenes(margenes: margenes, inventario: widget.inventario));
  }

  Future<void> _anular(EntradaRegistrada entrada) async {
    final t = Textos.of(context);
    final seguro = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(t.anularEntradaConfirmar),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t.anularEntrada)),
        ],
      ),
    );
    if (seguro != true) return;
    try {
      await widget.inventario.anularEntrada(entrada.id);
      _recargar();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.entradasRegistradas)),
      body: FutureBuilder(
        future: _entradas,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final entradas = estado.data;
          if (entradas == null) return const Center(child: CircularProgressIndicator());
          // Primero las que esperan su Costo.
          final ordenadas = [...entradas.where((e) => e.sinCosto), ...entradas.where((e) => !e.sinCosto)];
          return ListView(children: [
            for (final e in ordenadas)
              ListTile(
                title: Text([
                  formatoDiaYHora(e.fechaHora),
                  if (e.deQuien != null) e.deQuien!,
                  if (e.anulada) t.anulada,
                  if (e.sinCosto) t.sinCosto,
                ].join(' · ')),
                subtitle: Text('${e.usuarioNombre} · ${t.lineasN(e.lineas.length)}'),
                trailing: e.anulada
                    ? null
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (e.sinCosto) TextButton(onPressed: () => _completar(e), child: Text(t.completarCosto)),
                        IconButton(tooltip: t.anularEntrada, icon: const Icon(Icons.block), onPressed: () => _anular(e)),
                      ]),
              ),
          ]);
        },
      ),
    );
  }
}

class _DialogoCompletarCosto extends StatefulWidget {
  const _DialogoCompletarCosto({required this.entrada, required this.inventario});

  final EntradaRegistrada entrada;
  final InventarioRemoto inventario;

  @override
  State<_DialogoCompletarCosto> createState() => _DialogoCompletarCostoState();
}

class _DialogoCompletarCostoState extends State<_DialogoCompletarCosto> {
  late final _costos = {
    for (final (i, l) in widget.entrada.lineas.indexed)
      if (l['costo'] == null) i: TextEditingController(),
  };
  String? _error;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final costos = <int, double>{};
    for (final MapEntry(key: i, value: campo) in _costos.entries) {
      final costo = double.tryParse(campo.text.trim().replaceAll(',', '.'));
      if (costo != null) costos[i] = costo;
    }
    if (costos.isEmpty) {
      setState(() => _error = t.escribeAlgunCosto);
      return;
    }
    try {
      final margenes = await widget.inventario.completarCostos(widget.entrada.id, costos);
      if (mounted) Navigator.pop(context, margenes);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final lineas = widget.entrada.lineas;
    return AlertDialog(
      title: Text(t.completarCosto),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final MapEntry(key: i, value: campo) in _costos.entries)
              TextField(
                controller: campo,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${lineas[i]['cantidad']} ${lineas[i]['unidad']}',
                  prefixText: 'Q',
                  suffixText: t.porUnidad('${lineas[i]['unidad']}'),
                ),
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
        FilledButton(onPressed: _guardar, child: Text(t.guardar)),
      ],
    );
  }
}

/// El margen nuevo por Producto, con aviso si baja; el precio se edita ahí mismo.
class _DialogoMargenes extends StatelessWidget {
  const _DialogoMargenes({required this.margenes, required this.inventario});

  final List<MargenDeLinea> margenes;
  final InventarioRemoto inventario;

  String _porcentaje(double? m) => m == null ? '—' : '${(m * 100).toStringAsFixed(1)}%';

  Future<void> _editarPrecio(BuildContext context, MargenDeLinea m) async {
    final t = Textos.of(context);
    final campo = TextEditingController(text: m.precio?.toStringAsFixed(2) ?? '');
    final precio = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(m.nombre),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.precio, prefixText: 'Q'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, double.tryParse(campo.text.trim().replaceAll(',', '.'))), child: Text(t.guardar)),
        ],
      ),
    );
    if (precio == null || precio <= 0) return;
    try {
      await inventario.cambiarPrecio(m.productoId, precio);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.precioGuardado)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(t.margenNuevo),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final m in margenes)
            ListTile(
              title: Text(m.nombre),
              subtitle: Text('${_porcentaje(m.margenAnterior)} → ${_porcentaje(m.margenNuevo)}'
                  '${m.margenBaja ? ' · ${t.margenBaja}' : ''}'),
              leading: m.margenBaja ? Icon(Icons.warning_amber, color: Theme.of(context).colorScheme.error) : null,
              trailing: TextButton(onPressed: () => _editarPrecio(context, m), child: Text(t.editarPrecio)),
            ),
        ]),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(t.listo))],
    );
  }
}
