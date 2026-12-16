import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// Las Ventas que subieron las Cajas, para el Dueño, con el filtro "Ventas sin comprobante". Pide conexión.
class PantallaVentas extends StatefulWidget {
  const PantallaVentas({super.key, required this.api, this.sinComprobante = false});

  final ApiPos api;
  final bool sinComprobante;

  @override
  State<PantallaVentas> createState() => _PantallaVentasState();
}

class _PantallaVentasState extends State<PantallaVentas> {
  late bool _sinComprobante = widget.sinComprobante;
  late Future<List<Map<String, Object?>>> _ventas = _cargar();

  Future<List<Map<String, Object?>>> _cargar() async =>
      (await widget.api.get(_sinComprobante ? '/ventas?sinComprobante=true' : '/ventas') as List<Object?>).cast<Map<String, Object?>>();

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.ventas)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: Text(t.ventasSinComprobante),
              selected: _sinComprobante,
              onSelected: (v) => setState(() {
                _sinComprobante = v;
                _ventas = _cargar();
              }),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder(
            future: _ventas,
            builder: (context, estado) {
              if (estado.hasError) {
                return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(mensajeDeError(t, estado.error!)),
                    TextButton(onPressed: () => setState(() => _ventas = _cargar()), child: Text(t.reintentar)),
                  ]),
                );
              }
              final ventas = estado.data;
              if (ventas == null) return const Center(child: CircularProgressIndicator());
              if (ventas.isEmpty) return Center(child: Text(t.sinVentas));
              return ListView(children: [
                for (final v in ventas)
                  ListTile(
                    title: Text(v['numero'] as String),
                    subtitle: Text([
                      formatoDiaYHora(DateTime.parse(v['fechaHora'] as String)),
                      if (v['estado'] == 'anulada') t.anulada,
                      if (v['sinComprobante'] == true) t.comprobantePendiente,
                    ].join(' · ')),
                    trailing: Text(formatoQuetzales(Dinero.deQuetzales(v['total'] as num))),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => PantallaDetalleVenta(api: widget.api, ventaId: v['id'] as String),
                    )),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

/// El detalle de una Venta: líneas, pagos con su Comprobante (referencia o foto), Anulación y Devoluciones.
class PantallaDetalleVenta extends StatelessWidget {
  const PantallaDetalleVenta({super.key, required this.api, required this.ventaId});

  final ApiPos api;
  final String ventaId;

  static Dinero _q(Object? v) => Dinero.deQuetzales(v as num? ?? 0);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    return FutureBuilder(
      future: api.get('/ventas/$ventaId'),
      builder: (context, snap) {
        final v = snap.data as Map<String, Object?>?;
        return Scaffold(
          appBar: AppBar(title: Text(v == null ? t.ventas : t.ventaNumero(v['numero'] as String))),
          body: snap.hasError
              ? Center(child: Text(mensajeDeError(t, snap.error!)))
              : v == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(padding: const EdgeInsets.all(12), children: [
                      Text('${formatoDiaYHora(DateTime.parse(v['fechaHora'] as String))} · ${v['usuarioNombre']}'),
                      if (v['receptor'] case final Map<String, Object?> r when r['tipo'] != 'CF')
                        Text('${r['tipo']} ${r['documento']} · ${r['nombre'] ?? ''}'),
                      if ((v['marcas'] as List<Object?>? ?? const []).isNotEmpty)
                        Text((v['marcas'] as List<Object?>).join(' · '), style: TextStyle(color: tema.colorScheme.tertiary)),
                      const Divider(),
                      for (final l in (v['lineas'] as List<Object?>).cast<Map<String, Object?>>())
                        ListTile(
                          dense: true,
                          title: Text('${l['cantidad']} ${l['unidad']} ${l['descripcion']}'),
                          subtitle: l['nota'] == null ? null : Text(l['nota'] as String),
                          trailing: Text(formatoQuetzales(_q(l['total']))),
                        ),
                      ListTile(title: Text(t.total, style: tema.textTheme.titleMedium), trailing: Text(formatoQuetzales(_q(v['total'])))),
                      const Divider(),
                      for (final p in (v['pagos'] as List<Object?>).cast<Map<String, Object?>>()) ...[
                        ListTile(dense: true, title: Text(p['metodo'] as String), trailing: Text(formatoQuetzales(_q(p['monto'])))),
                        if (p['comprobante'] case final Map<String, Object?> c) ...[
                          if (c['referencia'] case final String ref) Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Text('${t.referencia}: $ref'),
                          ),
                          if (c['foto'] case final String foto) Padding(
                            padding: const EdgeInsets.all(8),
                            child: Image.memory(base64Decode(foto), height: 240, fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Text(t.fotoNoDisponible)),
                          ),
                        ],
                      ],
                      if (v['anulacion'] case final Map<String, Object?> a) ...[
                        const Divider(),
                        Text('${t.anulada}: ${a['motivo']} · ${a['pedidoPorNombre']} / ${a['autorizadoPorNombre']}',
                            style: TextStyle(color: tema.colorScheme.error)),
                      ],
                      for (final d in (v['devoluciones'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
                        Text('${t.devolucionDe(v['numero'] as String)}: ${formatoQuetzales(_q(d['monto']))} · ${d['pedidoPorNombre']}'),
                    ]),
        );
      },
    );
  }
}
