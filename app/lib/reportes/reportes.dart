import 'package:intl/intl.dart';

import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../formato.dart';

/// Los periodos de Reportes. [rango] da el primer y el último día, ambos incluidos.
enum Periodo {
  hoy,
  ayer,
  estaSemana,
  esteMes,
  mesPasado;

  (DateTime, DateTime) rango(DateTime hoy) {
    final dia = DateTime(hoy.year, hoy.month, hoy.day);
    return switch (this) {
      Periodo.hoy => (dia, dia),
      Periodo.ayer => (DateTime(dia.year, dia.month, dia.day - 1), DateTime(dia.year, dia.month, dia.day - 1)),
      // La semana empieza el lunes.
      Periodo.estaSemana => (DateTime(dia.year, dia.month, dia.day - (dia.weekday - DateTime.monday)), dia),
      Periodo.esteMes => (DateTime(dia.year, dia.month), dia),
      Periodo.mesPasado => (DateTime(dia.year, dia.month - 1), DateTime(dia.year, dia.month, 0)),
    };
  }
}

final _iso = DateFormat('yyyy-MM-dd');
final _dia = DateFormat('dd/MM/yyyy');

/// Periodo y filtros de un reporte, como van en la consulta.
class FiltroReporte {
  const FiltroReporte({required this.desde, required this.hasta, this.cajaId, this.usuarioId});

  final DateTime desde;
  final DateTime hasta;
  final String? cajaId;
  final String? usuarioId;

  String consulta({String? formato, Map<String, String> mas = const {}}) => Uri(queryParameters: {
        'desde': _iso.format(desde),
        'hasta': _iso.format(hasta),
        'cajaId': ?cajaId,
        'usuarioId': ?usuarioId,
        'formato': ?formato,
        ...mas,
      }).query;

  /// "15/12/2026" o "01/12/2026 a 16/12/2026".
  String get textoPeriodo => desde == hasta ? _dia.format(desde) : '${_dia.format(desde)} a ${_dia.format(hasta)}';
}

class TotalMetodo {
  const TotalMetodo(this.metodo, this.total);

  final String metodo;
  final Dinero total;
}

/// Una Caja con Ventas o cortes sin subir: "Caja 2 sin sincronizar desde las 3:15 PM".
class CajaSinSincronizar {
  const CajaSinSincronizar({required this.caja, required this.desde, required this.pendientes});

  final String caja;
  final DateTime? desde;
  final int pendientes;
}

/// El Resumen de ventas de un periodo.
class ResumenVentas {
  const ResumenVentas({
    required this.desde,
    required this.hasta,
    required this.ventas,
    required this.devoluciones,
    required this.netas,
    required this.numero,
    required this.porMetodo,
    required this.cobradoDeFiados,
    required this.sinSincronizar,
  });

  factory ResumenVentas.deJson(Map<String, Object?> j) => ResumenVentas(
        desde: DateTime.parse(j['desde'] as String),
        hasta: DateTime.parse(j['hasta'] as String),
        ventas: _q(j['ventas']),
        devoluciones: _q(j['devoluciones']),
        netas: _q(j['ventasNetas']),
        numero: j['numeroDeVentas'] as int,
        porMetodo: [
          for (final m in (j['porMetodo'] as List<Object?>).cast<Map<String, Object?>>()) TotalMetodo(m['metodo'] as String, _q(m['total'])),
        ],
        cobradoDeFiados: _q(j['cobradoDeFiados']),
        sinSincronizar: [
          for (final c in (j['sinSincronizar'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            CajaSinSincronizar(
              caja: c['caja'] as String,
              desde: c['ultimaSincronizacion'] == null ? null : DateTime.parse(c['ultimaSincronizacion'] as String),
              pendientes: c['pendientes'] as int,
            ),
        ],
      );

  static Dinero _q(Object? v) => Dinero.deQuetzales(v as num? ?? 0);

  final DateTime desde;
  final DateTime hasta;
  final Dinero ventas;
  final Dinero devoluciones;
  final Dinero netas;
  final int numero;
  final List<TotalMetodo> porMetodo;
  final Dinero cobradoDeFiados;
  final List<CajaSinSincronizar> sinSincronizar;

  /// Para compartir por WhatsApp (los asteriscos son negrita).
  String comoTexto(String negocio) {
    final periodo = FiltroReporte(desde: desde, hasta: hasta).textoPeriodo;
    return [
      '*Resumen de ventas*',
      negocio,
      periodo,
      '',
      'Ventas: ${formatoQuetzales(ventas)}',
      'Devoluciones: ${formatoQuetzales(Dinero.cero - devoluciones)}',
      '*Ventas netas: ${formatoQuetzales(netas)}*',
      'Número de Ventas: $numero',
      '',
      for (final m in porMetodo) '${m.metodo}: ${formatoQuetzales(m.total)}',
      '',
      'Cobrado de Fiados: ${formatoQuetzales(cobradoDeFiados)}',
    ].join('\n');
  }
}

/// Un Producto en "Más vendidos": sus Presentaciones ya suman en Unidad base.
class ProductoVendido {
  ProductoVendido.deJson(Map<String, Object?> j)
      : nombre = j['nombre'] as String,
        monto = Dinero.deQuetzales(j['monto'] as num),
        ganancia = j['ganancia'] == null ? null : Dinero.deQuetzales(j['ganancia'] as num),
        cantidadBase = (j['cantidadBase'] as num).toDouble(),
        unidadBase = j['unidadBase'] as String,
        cantidadAlmacen = (j['cantidadAlmacen'] as num?)?.toDouble(),
        unidadAlmacen = j['unidadAlmacen'] as String?;

  final String nombre;
  final Dinero monto;

  /// Null si ninguna de sus líneas tenía Costo.
  final Dinero? ganancia;
  final double cantidadBase;
  final String unidadBase;
  final double? cantidadAlmacen;
  final String? unidadAlmacen;
}

class LineaSinCosto {
  LineaSinCosto.deJson(Map<String, Object?> j)
      : ventaNumero = j['ventaNumero'] as String,
        descripcion = j['descripcion'] as String,
        total = Dinero.deQuetzales(j['total'] as num);

  final String ventaNumero;
  final String descripcion;
  final Dinero total;
}

/// Ganancia del periodo: lo vendido con Costo menos su Costo guardado y lo devuelto; las líneas sin Costo van aparte.
class ReporteGanancia {
  ReporteGanancia.deJson(Map<String, Object?> j)
      : ventasConCosto = Dinero.deQuetzales(j['ventasConCosto'] as num),
        costo = Dinero.deQuetzales(j['costo'] as num),
        devuelta = Dinero.deQuetzales(j['gananciaDevuelta'] as num? ?? 0),
        ganancia = Dinero.deQuetzales(j['ganancia'] as num),
        margen = (j['margen'] as num?)?.toDouble(),
        montoSinCosto = Dinero.deQuetzales(j['montoSinCosto'] as num? ?? 0),
        sinCosto = [for (final l in (j['sinCosto'] as List<Object?>).cast<Map<String, Object?>>()) LineaSinCosto.deJson(l)];

  final Dinero ventasConCosto;
  final Dinero costo;
  final Dinero devuelta;
  final Dinero ganancia;
  final double? margen;
  final Dinero montoSinCosto;
  final List<LineaSinCosto> sinCosto;
}

/// Los reportes del Dueño en la API. Piden conexión.
class ReportesRemotos {
  const ReportesRemotos(this.api);

  final ApiPos api;

  Future<ResumenVentas> resumen(FiltroReporte filtro) async =>
      ResumenVentas.deJson(await api.get('/reportes/resumen?${filtro.consulta()}') as Map<String, Object?>);

  Future<List<ProductoVendido>> masVendidos(FiltroReporte filtro, {required bool porGanancia}) async => [
        for (final p in await api.get('/reportes/mas-vendidos?${filtro.consulta(mas: {'orden': porGanancia ? 'ganancia' : 'monto'})}') as List<Object?>)
          ProductoVendido.deJson(p as Map<String, Object?>),
      ];

  Future<ReporteGanancia> ganancia(FiltroReporte filtro) async =>
      ReporteGanancia.deJson(await api.get('/reportes/ganancia?${filtro.consulta()}') as Map<String, Object?>);

  Future<Map<String, Object?>> cortes(FiltroReporte filtro) async =>
      await api.get('/reportes/cortes?${filtro.consulta()}') as Map<String, Object?>;

  Future<List<Map<String, Object?>>> anulacionesYDevoluciones(FiltroReporte filtro) async =>
      (await api.get('/reportes/anulaciones-devoluciones?${filtro.consulta()}') as List<Object?>).cast<Map<String, Object?>>();

  /// Las notas al corte se agregan; el corte no cambia.
  Future<void> notaAlCorte(String turnoId, String nota) => api.post('/turnos/$turnoId/notas', {'nota': nota});

  /// El reporte en Excel, para compartirlo como archivo.
  Future<List<int>> excel(String reporte, FiltroReporte filtro, {Map<String, String> mas = const {}}) =>
      api.descargar('/reportes/$reporte?${filtro.consulta(formato: 'xlsx', mas: mas)}');
}
