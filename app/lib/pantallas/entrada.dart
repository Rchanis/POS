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
/// Desde aquí el Dueño hace un Ajuste o pone el Mínimo.
class PantallaHistorial extends StatefulWidget {
  const PantallaHistorial({super.key, required this.producto, required this.inventario});

  final Producto producto;
  final InventarioRemoto inventario;

  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  late Future<List<MovimientoDeInventario>> _movimientos = widget.inventario.historial(widget.producto.id);

  Future<void> _ajustar() async {
    final hecho = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoAjuste(producto: widget.producto, inventario: widget.inventario),
    );
    if (hecho == true) setState(() => _movimientos = widget.inventario.historial(widget.producto.id));
  }

  Future<void> _minimo() async {
    final t = Textos.of(context);
    final campo = TextEditingController();
    final minimo = await showDialog<(double?,)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.minimo),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: widget.producto.unidadBase.plural, hintText: t.sinMinimo),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, (double.tryParse(campo.text.trim().replaceAll(',', '.')),)), child: Text(t.guardar)),
        ],
      ),
    );
    if (minimo == null) return;
    try {
      await widget.inventario.ponerMinimo(widget.producto.id, minimo.$1);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  /// Cambiar el Costo a mano: queda en el historial.
  Future<void> _costo() async {
    final t = Textos.of(context);
    final campo = TextEditingController();
    final costo = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.costoPor(widget.producto.unidadBase.nombre)),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: 'Q'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, double.tryParse(campo.text.trim().replaceAll(',', '.'))), child: Text(t.guardar)),
        ],
      ),
    );
    if (costo == null || costo < 0) return;
    try {
      await widget.inventario.cambiarCosto(widget.producto.id, costo);
      setState(() => _movimientos = widget.inventario.historial(widget.producto.id));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final producto = widget.producto;
    return Scaffold(
      appBar: AppBar(title: Text(producto.nombre), actions: [
        if (producto.llevaExistencias) TextButton(onPressed: _ajustar, child: Text(t.ajuste)),
        if (producto.llevaExistencias) TextButton(onPressed: _minimo, child: Text(t.minimo)),
        TextButton(onPressed: _costo, child: Text(t.costo)),
      ]),
      body: FutureBuilder(
        future: _movimientos,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final movimientos = estado.data;
          if (movimientos == null) return const Center(child: CircularProgressIndicator());
          return ListView(children: [
            ListTile(title: Text(t.existenciasActuales(movimientos.isEmpty
                ? producto.existenciasComoTexto
                : Medidas.formato(movimientos.first.existenciasDespues, producto.unidadBase)))),
            const Divider(),
            for (final m in movimientos)
              ListTile(
                leading: Icon(m.cantidad.milesimas > 0 ? Icons.call_received : Icons.call_made),
                title: Text('${t.tipoDeMovimientoDeInventario(m.tipo)}'
                    '${m.motivo == null ? '' : ' (${t.motivoDeAjuste(m.motivo!)})'} · '
                    '${m.cantidad.milesimas > 0 ? '+' : ''}${Medidas.formato(m.cantidad, producto.unidadBase)}'),
                subtitle: Text([
                  m.usuarioNombre,
                  if (m.deQuien != null) m.deQuien!,
                  if (m.nota != null) m.nota!,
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

/// Ajuste de Existencias con motivo fijo. El Conteo físico pide lo contado; los demás, cuánto sale (o entra, con "Otro").
class DialogoAjuste extends StatefulWidget {
  const DialogoAjuste({super.key, required this.producto, required this.inventario});

  final Producto producto;
  final InventarioRemoto inventario;

  @override
  State<DialogoAjuste> createState() => _DialogoAjusteState();
}

class _DialogoAjusteState extends State<DialogoAjuste> {
  MotivoAjuste _motivo = MotivoAjuste.conteo;
  final _cantidad = TextEditingController();
  final _nota = TextEditingController();
  String? _error;

  Future<void> _guardar() async {
    final t = Textos.of(context);
    final numero = double.tryParse(_cantidad.text.trim().replaceAll(',', '.'));
    if (numero == null) {
      setState(() => _error = t.cantidadInvalida);
      return;
    }
    try {
      // Fuera del Conteo y de "Otro", el número es lo que sale: se manda negativo.
      await widget.inventario.ajustar(
        widget.producto.id,
        _motivo,
        contado: _motivo == MotivoAjuste.conteo ? numero : null,
        cantidad: switch (_motivo) { MotivoAjuste.conteo => null, MotivoAjuste.otro => numero, _ => -numero.abs() },
        nota: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = mensajeDeError(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text('${t.ajuste}: ${widget.producto.nombre}'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<MotivoAjuste>(
            initialValue: _motivo,
            decoration: InputDecoration(labelText: t.motivo),
            items: [for (final m in MotivoAjuste.values) DropdownMenuItem(value: m, child: Text(t.motivoDeAjuste(m.name)))],
            onChanged: (m) => setState(() => _motivo = m ?? MotivoAjuste.conteo),
          ),
          TextField(
            controller: _cantidad,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: InputDecoration(
              labelText: switch (_motivo) {
                MotivoAjuste.conteo => t.cuantoHay,
                MotivoAjuste.otro => t.cuantoCambia,
                _ => t.cuantoSale,
              },
              suffixText: widget.producto.unidadBase.plural,
            ),
          ),
          TextField(controller: _nota, decoration: InputDecoration(labelText: _motivo == MotivoAjuste.otro ? t.nota : t.notaOpcional)),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _guardar, child: Text(t.guardar)),
      ],
    );
  }
}
