import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../catalogo/catalogo_remoto.dart';
import '../dominio/dinero.dart';
import '../documentos/compartir.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import '../reportes/reportes.dart';
import '../catalogo/inventario_remoto.dart';
import 'existencias_bajas.dart';
import 'fiados.dart';
import 'para_facturar.dart';
import 'productos.dart';
import 'ventas.dart';

/// "Reportes" del Dueño, en cualquier dispositivo y pensada primero para celular: periodo, filtros de Caja y
/// Cajero, y cada reporte en su pestaña. Pide conexión.
class PantallaReportes extends StatefulWidget {
  const PantallaReportes({super.key, required this.api, required this.negocio, this.hoy});

  final ApiPos api;
  final String negocio;

  /// Para pruebas; por omisión, hoy en Guatemala.
  final DateTime? hoy;

  @override
  State<PantallaReportes> createState() => _PantallaReportesState();
}

class _PantallaReportesState extends State<PantallaReportes> {
  Periodo? _periodo = Periodo.hoy;
  DateTimeRange? _rango;
  String? _cajaId;
  String? _usuarioId;
  late final Future<(List<CajaConDiseno>, List<Map<String, Object?>>)> _opciones = _cargarOpciones();

  DateTime get _hoy => widget.hoy ?? enGuatemala(DateTime.now());

  Future<(List<CajaConDiseno>, List<Map<String, Object?>>)> _cargarOpciones() async => (
        await CatalogoRemoto(widget.api).cajas(),
        (await widget.api.get('/usuarios') as List<Object?>).cast<Map<String, Object?>>(),
      );

  FiltroReporte get _filtro {
    final (desde, hasta) = _periodo?.rango(_hoy) ?? (_rango!.start, _rango!.end);
    return FiltroReporte(desde: desde, hasta: hasta, cajaId: _cajaId, usuarioId: _usuarioId);
  }

  String _nombrePeriodo(Textos t, Periodo p) => switch (p) {
        Periodo.hoy => t.periodoHoy,
        Periodo.ayer => t.periodoAyer,
        Periodo.estaSemana => t.periodoEstaSemana,
        Periodo.esteMes => t.periodoEsteMes,
        Periodo.mesPasado => t.periodoMesPasado,
      };

  Future<void> _elegirRango() async {
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: _hoy,
      initialDateRange: _rango,
    );
    if (rango != null) {
      setState(() {
        _rango = rango;
        _periodo = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final filtro = _filtro;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.reportes),
          actions: [
            PopupMenuButton<Widget Function()>(
              tooltip: t.masReportes,
              onSelected: (pantalla) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => pantalla())),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => PantallaExistenciasBajas(inventario: InventarioRemoto(widget.api)),
                  child: Text(t.existenciasBajas),
                ),
                PopupMenuItem(value: () => PantallaFiados(api: widget.api, negocio: widget.negocio), child: Text(t.fiados)),
                PopupMenuItem(value: () => PantallaParaFacturar(api: widget.api), child: Text(t.paraFacturar)),
                PopupMenuItem(value: () => PantallaVentas(api: widget.api, sinComprobante: true), child: Text(t.ventasSinComprobante)),
              ],
            ),
          ],
          bottom: TabBar(isScrollable: true, tabs: [Tab(text: t.resumenDeVentas), Tab(text: t.masVendidos), Tab(text: t.ganancia), Tab(text: t.cortesDeCaja), Tab(text: t.anulacionesYDevoluciones)]),
        ),
        body: Column(children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(children: [
              for (final p in Periodo.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_nombrePeriodo(t, p)),
                    selected: _periodo == p,
                    onSelected: (_) => setState(() => _periodo = p),
                  ),
                ),
              ChoiceChip(
                label: Text(_periodo == null ? filtro.textoPeriodo : t.periodoRango),
                selected: _periodo == null,
                onSelected: (_) => _elegirRango(),
              ),
            ]),
          ),
          FutureBuilder(
            future: _opciones,
            builder: (context, snap) {
              final (cajas, usuarios) = snap.data ?? (const <CajaConDiseno>[], const <Map<String, Object?>>[]);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  Expanded(
                    child: DropdownButton<String?>(
                      isExpanded: true,
                      value: _cajaId,
                      items: [
                        DropdownMenuItem(value: null, child: Text(t.todasLasCajas)),
                        for (final c in cajas) DropdownMenuItem(value: c.id, child: Text(c.nombre)),
                      ],
                      onChanged: (v) => setState(() => _cajaId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String?>(
                      isExpanded: true,
                      value: _usuarioId,
                      items: [
                        DropdownMenuItem(value: null, child: Text(t.todosLosCajeros)),
                        for (final u in usuarios) DropdownMenuItem(value: u['id'] as String, child: Text(u['nombre'] as String)),
                      ],
                      onChanged: (v) => setState(() => _usuarioId = v),
                    ),
                  ),
                ]),
              );
            },
          ),
          Expanded(
            child: TabBarView(children: [
              VistaResumen(key: ValueKey(filtro.consulta()), reportes: ReportesRemotos(widget.api), filtro: filtro, negocio: widget.negocio),
              VistaMasVendidos(key: ValueKey('mv${filtro.consulta()}'), reportes: ReportesRemotos(widget.api), filtro: filtro),
              VistaGanancia(key: ValueKey('g${filtro.consulta()}'), reportes: ReportesRemotos(widget.api), filtro: filtro),
              VistaCortes(key: ValueKey('c${filtro.consulta()}'), reportes: ReportesRemotos(widget.api), filtro: filtro),
              VistaAnulaciones(key: ValueKey('a${filtro.consulta()}'), reportes: ReportesRemotos(widget.api), filtro: filtro),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Botones para bajar un reporte en Excel o compartirlo como texto.
class BotonesExportar extends StatelessWidget {
  const BotonesExportar({super.key, required this.excel, required this.nombre, this.texto});

  final Future<List<int>> Function() excel;
  final String nombre;
  final String Function()? texto;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    Future<void> intentar(Future<void> Function() accion) async {
      try {
        await accion();
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
      }
    }

    return Wrap(spacing: 8, children: [
      OutlinedButton.icon(
        icon: const Icon(Icons.table_view),
        label: Text(t.descargarExcel),
        onPressed: () => intentar(() async => Compartir.archivo(await excel(), '$nombre.xlsx')),
      ),
      if (texto case final texto?)
        OutlinedButton.icon(
          icon: const Icon(Icons.chat_outlined),
          label: Text(t.compartirWhatsApp),
          onPressed: () => intentar(() => Compartir.texto(texto(), titulo: nombre)),
        ),
    ]);
  }
}

/// El Resumen de ventas: Ventas, Devoluciones, netas, métodos y lo cobrado de Fiados aparte.
class VistaResumen extends StatefulWidget {
  const VistaResumen({super.key, required this.reportes, required this.filtro, required this.negocio});

  final ReportesRemotos reportes;
  final FiltroReporte filtro;
  final String negocio;

  @override
  State<VistaResumen> createState() => _VistaResumenState();
}

class _VistaResumenState extends State<VistaResumen> {
  late final Future<ResumenVentas> _resumen = widget.reportes.resumen(widget.filtro);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    return FutureBuilder(
      future: _resumen,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
        final r = snap.data;
        if (r == null) return const Center(child: CircularProgressIndicator());
        Widget fila(String etiqueta, String valor, {bool fuerte = false}) => ListTile(
              dense: !fuerte,
              title: Text(etiqueta, style: fuerte ? tema.textTheme.titleMedium : null),
              trailing: Text(valor, style: fuerte ? tema.textTheme.titleLarge : tema.textTheme.bodyLarge),
            );
        return ListView(padding: const EdgeInsets.all(8), children: [
          for (final c in r.sinSincronizar)
            Card(
              color: tema.colorScheme.tertiaryContainer,
              child: ListTile(
                leading: const Icon(Icons.cloud_off),
                title: Text(c.desde == null ? t.cajaNuncaSincronizada(c.caja) : t.cajaSinSincronizarDesde(c.caja, formatoDiaYHora(c.desde!))),
                subtitle: c.pendientes > 0 ? Text(t.pendientesDeSubir(c.pendientes)) : null,
              ),
            ),
          fila(t.ventas, formatoQuetzales(r.ventas)),
          fila(t.devoluciones, formatoQuetzales(r.devoluciones)),
          fila(t.ventasNetas, formatoQuetzales(r.netas), fuerte: true),
          fila(t.numeroDeVentas, '${r.numero}'),
          const Divider(),
          for (final m in r.porMetodo) fila(m.metodo, formatoQuetzales(m.total)),
          const Divider(),
          fila(t.cobradoDeFiados, formatoQuetzales(r.cobradoDeFiados)),
          const SizedBox(height: 12),
          BotonesExportar(
            nombre: '${t.resumenDeVentas} ${widget.filtro.textoPeriodo}'.replaceAll('/', '-'),
            excel: () => widget.reportes.excel('resumen', widget.filtro),
            texto: () => r.comoTexto(widget.negocio),
          ),
        ]);
      },
    );
  }
}

String _cantidad(double c) => c == c.roundToDouble() ? c.toStringAsFixed(0) : c.toStringAsFixed(2);

/// Productos más vendidos, por monto o por Ganancia, con Cantidad en Unidad base y en Unidad de almacén.
class VistaMasVendidos extends StatefulWidget {
  const VistaMasVendidos({super.key, required this.reportes, required this.filtro});

  final ReportesRemotos reportes;
  final FiltroReporte filtro;

  @override
  State<VistaMasVendidos> createState() => _VistaMasVendidosState();
}

class _VistaMasVendidosState extends State<VistaMasVendidos> {
  bool _porGanancia = false;
  late Future<List<ProductoVendido>> _lista = _cargar();

  Future<List<ProductoVendido>> _cargar() => widget.reportes.masVendidos(widget.filtro, porGanancia: _porGanancia);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return ListView(padding: const EdgeInsets.all(8), children: [
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: false, label: Text(t.porMonto)),
          ButtonSegment(value: true, label: Text(t.porGanancia)),
        ],
        selected: {_porGanancia},
        onSelectionChanged: (s) => setState(() {
          _porGanancia = s.single;
          _lista = _cargar();
        }),
      ),
      FutureBuilder(
        future: _lista,
        builder: (context, snap) {
          if (snap.hasError) return Padding(padding: const EdgeInsets.all(16), child: Text(mensajeDeError(t, snap.error!)));
          final lista = snap.data;
          if (lista == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          return Column(children: [
            for (final (i, p) in lista.indexed)
              ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(p.nombre),
                subtitle: Text([
                  '${_cantidad(p.cantidadBase)} ${p.unidadBase}',
                  if (p.cantidadAlmacen case final c?) '${_cantidad(c)} ${p.unidadAlmacen}',
                ].join(' · ')),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(formatoQuetzales(p.monto)),
                  Text(p.ganancia == null ? t.sinCosto : '${t.ganancia} ${formatoQuetzales(p.ganancia!)}',
                      style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
          ]);
        },
      ),
      const SizedBox(height: 12),
      BotonesExportar(
        nombre: '${t.masVendidos} ${widget.filtro.textoPeriodo}'.replaceAll('/', '-'),
        excel: () => widget.reportes.excel('mas-vendidos', widget.filtro, mas: {'orden': _porGanancia ? 'ganancia' : 'monto'}),
      ),
    ]);
  }
}

/// Ganancia del periodo, con las líneas sin Costo aparte.
class VistaGanancia extends StatefulWidget {
  const VistaGanancia({super.key, required this.reportes, required this.filtro});

  final ReportesRemotos reportes;
  final FiltroReporte filtro;

  @override
  State<VistaGanancia> createState() => _VistaGananciaState();
}

class _VistaGananciaState extends State<VistaGanancia> {
  late final Future<ReporteGanancia> _ganancia = widget.reportes.ganancia(widget.filtro);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    return FutureBuilder(
      future: _ganancia,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
        final g = snap.data;
        if (g == null) return const Center(child: CircularProgressIndicator());
        return ListView(padding: const EdgeInsets.all(8), children: [
          ListTile(dense: true, title: Text(t.ventasConCosto), trailing: Text(formatoQuetzales(g.ventasConCosto))),
          ListTile(dense: true, title: Text(t.costo), trailing: Text(formatoQuetzales(Dinero.cero - g.costo))),
          if (!g.devuelta.esCero)
            ListTile(dense: true, title: Text(t.devoluciones), trailing: Text(formatoQuetzales(Dinero.cero - g.devuelta))),
          ListTile(
            title: Text(t.ganancia, style: tema.textTheme.titleMedium),
            subtitle: g.margen == null ? null : Text(t.margenPorcentaje(g.margen!.toStringAsFixed(1))),
            trailing: Text(formatoQuetzales(g.ganancia), style: tema.textTheme.titleLarge),
          ),
          if (g.sinCosto.isNotEmpty) ...[
            const Divider(),
            ListTile(
              title: Text(t.lineasSinCosto, style: tema.textTheme.titleSmall),
              trailing: Text(formatoQuetzales(g.montoSinCosto)),
            ),
            for (final l in g.sinCosto)
              ListTile(dense: true, title: Text('${l.ventaNumero} · ${l.descripcion}'), trailing: Text(formatoQuetzales(l.total))),
          ],
          const SizedBox(height: 12),
          BotonesExportar(
            nombre: '${t.ganancia} ${widget.filtro.textoPeriodo}'.replaceAll('/', '-'),
            excel: () => widget.reportes.excel('ganancia', widget.filtro),
          ),
        ]);
      },
    );
  }
}

/// Cortes de caja con esperado, contado, diferencia y notas; y lo que faltó y sobró por Cajero.
class VistaCortes extends StatefulWidget {
  const VistaCortes({super.key, required this.reportes, required this.filtro});

  final ReportesRemotos reportes;
  final FiltroReporte filtro;

  @override
  State<VistaCortes> createState() => _VistaCortesState();
}

class _VistaCortesState extends State<VistaCortes> {
  late Future<Map<String, Object?>> _cortes = widget.reportes.cortes(widget.filtro);

  static Dinero _q(Object? v) => Dinero.deQuetzales(v as num? ?? 0);

  Future<void> _agregarNota(String turnoId) async {
    final t = Textos.of(context);
    final control = TextEditingController();
    final nota = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.notaAlCorte),
        content: TextField(controller: control, autofocus: true, maxLines: 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, control.text.trim()), child: Text(t.guardar)),
        ],
      ),
    );
    if (nota == null || nota.isEmpty || !mounted) return;
    try {
      await widget.reportes.notaAlCorte(turnoId, nota);
      setState(() => _cortes = widget.reportes.cortes(widget.filtro));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final tema = Theme.of(context);
    return FutureBuilder(
      future: _cortes,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
        final datos = snap.data;
        if (datos == null) return const Center(child: CircularProgressIndicator());
        final cortes = (datos['cortes'] as List<Object?>).cast<Map<String, Object?>>();
        final porCajero = (datos['porCajero'] as List<Object?>).cast<Map<String, Object?>>();
        return ListView(padding: const EdgeInsets.all(8), children: [
          for (final c in porCajero)
            ListTile(
              dense: true,
              leading: const Icon(Icons.person_outline),
              title: Text(c['nombre'] as String),
              trailing: Text('${t.faltantes} ${formatoQuetzales(_q(c['faltantes']))} · ${t.sobrantes} ${formatoQuetzales(_q(c['sobrantes']))}'),
            ),
          if (porCajero.isNotEmpty) const Divider(),
          for (final c in cortes)
            Card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ListTile(
                  title: Text('${c['caja']} · ${c['cajero']}'),
                  subtitle: Text('${formatoDiaYHora(DateTime.parse(c['cerradoEn'] as String))} · '
                      '${t.esperado} ${formatoQuetzales(_q(c['esperado']))} · ${t.contado} ${formatoQuetzales(_q(c['contado']))}'),
                  trailing: Text(formatoQuetzales(_q(c['diferencia'])),
                      style: TextStyle(color: _q(c['diferencia']).esNegativo ? tema.colorScheme.error : null)),
                ),
                for (final n in (c['notas'] as List<Object?>).cast<String>())
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: Text('• $n')),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => _agregarNota(c['turnoId'] as String), child: Text(t.agregarNota)),
                ),
              ]),
            ),
          const SizedBox(height: 12),
          BotonesExportar(
            nombre: '${t.cortesDeCaja} ${widget.filtro.textoPeriodo}'.replaceAll('/', '-'),
            excel: () => widget.reportes.excel('cortes', widget.filtro),
          ),
        ]);
      },
    );
  }
}

/// Anulaciones y Devoluciones del periodo con quién pidió y quién autorizó.
class VistaAnulaciones extends StatefulWidget {
  const VistaAnulaciones({super.key, required this.reportes, required this.filtro});

  final ReportesRemotos reportes;
  final FiltroReporte filtro;

  @override
  State<VistaAnulaciones> createState() => _VistaAnulacionesState();
}

class _VistaAnulacionesState extends State<VistaAnulaciones> {
  late final Future<List<Map<String, Object?>>> _lista = widget.reportes.anulacionesYDevoluciones(widget.filtro);

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return FutureBuilder(
      future: _lista,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(mensajeDeError(t, snap.error!)));
        final lista = snap.data;
        if (lista == null) return const Center(child: CircularProgressIndicator());
        return ListView(padding: const EdgeInsets.all(8), children: [
          for (final x in lista)
            ListTile(
              leading: Icon(x['tipo'] == 'anulacion' ? Icons.block : Icons.undo),
              title: Text('${x['tipo'] == 'anulacion' ? t.anulacion : t.devolucion} ${x['ventaNumero']}'),
              subtitle: Text([
                formatoDiaYHora(DateTime.parse(x['fecha'] as String)),
                t.pidioYAutorizo(x['pedidoPor'] as String, x['autorizadoPor'] as String),
                if (x['motivo'] case final String motivo) motivo,
              ].join(' · ')),
              trailing: Text(formatoQuetzales(Dinero.deQuetzales(x['monto'] as num))),
            ),
          const SizedBox(height: 12),
          BotonesExportar(
            nombre: '${t.anulacionesYDevoluciones} ${widget.filtro.textoPeriodo}'.replaceAll('/', '-'),
            excel: () => widget.reportes.excel('anulaciones-devoluciones', widget.filtro),
          ),
        ]);
      },
    );
  }
}
