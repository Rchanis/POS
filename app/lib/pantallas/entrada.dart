import 'package:material_ui/material_ui.dart';

import '../caja/texto.dart';
import '../catalogo/catalogo_remoto.dart';
import '../catalogo/inventario_remoto.dart';
import '../catalogo/producto.dart';
import '../dominio/medidas.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Entrada de mercadería: varias líneas, escaneando o buscando, en cualquier unidad del Producto. Pide conexión.
class PantallaEntrada extends StatefulWidget {
  const PantallaEntrada({super.key, required this.catalogo, required this.inventario, required this.conCosto});

  final CatalogoRemoto catalogo;
  final InventarioRemoto inventario;

  /// El Cajero registra solo Cantidades.
  final bool conCosto;

  @override
  State<PantallaEntrada> createState() => _PantallaEntradaState();
}

class _PantallaEntradaState extends State<PantallaEntrada> {
  final _deQuien = TextEditingController();
  final _nota = TextEditingController();
  final _buscar = TextEditingController();
  final _lineas = <LineaDeEntrada>[];
  List<Producto> _productos = const [];
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    widget.catalogo.productos().then((p) {
      if (mounted) setState(() => _productos = [for (final x in p) if (x.llevaExistencias) x]);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = mensajeDeError(Textos.of(context), e));
    });
  }

  List<Producto> get _coincidencias {
    final texto = normalizar(_buscar.text.trim());
    if (texto.isEmpty) return const [];
    return [
      for (final p in _productos)
        if (normalizar(p.nombre).contains(texto) || p.codigos.any((c) => c.contains(texto))) p,
    ].take(8).toList();
  }

  /// Escanear el código de una Presentación arma la línea en esa unidad.
  void _agregarPorCodigo(String codigo) {
    for (final p in _productos) {
      if (p.codigo == codigo) return _agregar(p);
      for (final pr in p.presentaciones) {
        if (pr.codigo == codigo) return _agregar(p, (pr.unidad, pr.equivalencia));
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Textos.of(context).codigoNoRegistrado)));
  }

  void _agregar(Producto producto, [(Unidad, double)? unidad]) {
    final (u, equivalencia) = unidad ?? (producto.unidadBase, 1.0);
    setState(() {
      _lineas.add(LineaDeEntrada(producto: producto, unidad: u, equivalencia: equivalencia));
      _buscar.clear();
    });
  }

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final lineas = [for (final l in _lineas) if ((l.cantidad ?? 0) > 0) l];
    if (lineas.isEmpty) {
      setState(() => _error = t.entradaSinLineas);
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.inventario.registrarEntrada(
        deQuien: _deQuien.text.trim().isEmpty ? null : _deQuien.text.trim(),
        nota: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
        lineas: lineas,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  double? _numero(String texto) => double.tryParse(texto.trim().replaceAll(',', ''));

  Widget _linea(LineaDeEntrada linea) {
    final t = Textos.of(context);
    final unidades = linea.producto.unidadesDeEntrada;
    final base = linea.producto.unidadBase;
    final cantidadBase = linea.cantidad == null ? null : Cantidad.deNumero(linea.cantidad! * linea.equivalencia);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          Text(linea.producto.nombre, style: Theme.of(context).textTheme.titleSmall),
          SizedBox(
            width: 80,
            child: TextField(
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(hintText: t.cantidad, isDense: true),
              onChanged: (v) => setState(() => linea.cantidad = _numero(v)),
            ),
          ),
          DropdownButton<String>(
            value: linea.unidad.codigo,
            items: [for (final (u, _) in unidades) DropdownMenuItem(value: u.codigo, child: Text(u.plural))],
            onChanged: (codigo) => setState(() {
              final (u, equivalencia) = unidades.firstWhere((x) => x.$1.codigo == codigo);
              linea.unidad = u;
              linea.equivalencia = equivalencia;
            }),
          ),
          if (linea.unidad.codigo != base.codigo)
            SizedBox(
              width: 120,
              child: TextFormField(
                key: ValueKey('eq-${linea.hashCode}-${linea.unidad.codigo}'),
                initialValue: Medidas.formatoNumero(Cantidad.deNumero(linea.equivalencia)),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t.equivalenciaReal(base.plural), isDense: true),
                onChanged: (v) => setState(() => linea.equivalencia = _numero(v) ?? linea.equivalencia),
              ),
            ),
          if (widget.conCosto)
            SizedBox(
              width: 130,
              child: TextField(
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: t.costoPor(linea.unidad.nombre), prefixText: 'Q', isDense: true),
                onChanged: (v) => setState(() => linea.costo = _numero(v)),
              ),
            ),
          if (cantidadBase != null) Text(t.subenExistencias(Medidas.formato(cantidadBase, base))),
          IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _lineas.remove(linea))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.nuevaEntrada),
        actions: [TextButton(onPressed: _guardando ? null : _guardar, child: Text(t.guardar))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _deQuien, decoration: InputDecoration(labelText: t.deQuienViene)),
        TextField(controller: _nota, decoration: InputDecoration(labelText: t.notaOpcional)),
        const SizedBox(height: 12),
        for (final l in _lineas) _linea(l),
        TextField(
          controller: _buscar,
          autofocus: true,
          decoration: InputDecoration(prefixIcon: const Icon(Icons.qr_code_scanner), hintText: t.buscarOEscanear),
          onChanged: (_) => setState(() {}),
          onSubmitted: (texto) {
            if (texto.trim().isNotEmpty) _agregarPorCodigo(texto.trim());
          },
        ),
        for (final p in _coincidencias) ListTile(title: Text(p.nombre), onTap: () => _agregar(p)),
        if (_error != null) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      ]),
    );
  }
}

/// El historial de un Producto: quién hizo cada movimiento y las Existencias después. El Costo solo lo ve el Dueño.
class PantallaHistorial extends StatelessWidget {
  const PantallaHistorial({super.key, required this.producto, required this.inventario});

  final Producto producto;
  final InventarioRemoto inventario;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(producto.nombre)),
      body: FutureBuilder(
        future: inventario.historial(producto.id),
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final movimientos = estado.data;
          if (movimientos == null) return const Center(child: CircularProgressIndicator());
          return ListView(children: [
            ListTile(title: Text(t.existenciasActuales(producto.existenciasComoTexto))),
            const Divider(),
            for (final m in movimientos)
              ListTile(
                leading: Icon(m.tipo == 'entrada' ? Icons.call_received : Icons.call_made),
                title: Text('${m.tipo == 'entrada' ? t.movimientoEntrada : t.movimientoVenta} · '
                    '${m.cantidad.milesimas > 0 ? '+' : ''}${Medidas.formato(m.cantidad, producto.unidadBase)}'),
                subtitle: Text([
                  m.usuarioNombre,
                  if (m.deQuien != null) m.deQuien!,
                  if (m.costo != null) t.costoPor('${producto.unidadBase.nombre}: Q${m.costo!.toStringAsFixed(2)}'),
                ].join(' · ')),
                trailing: Text(Medidas.formato(m.existenciasDespues, producto.unidadBase)),
              ),
          ]);
        },
      ),
    );
  }
}
