import '../dominio/dinero.dart';

/// Falta el motivo de un movimiento de efectivo.
class FaltaMotivo implements Exception {
  const FaltaMotivo();
}

/// Un monto que no tiene sentido (cero, negativo o mayor que lo disponible).
class MontoInvalido implements Exception {
  const MontoInvalido();
}

enum TipoMovimiento { entrada, salida }

enum ResultadoCorte { cuadra, faltante, sobrante }

/// El Turno de la Caja: de la apertura con su Fondo inicial hasta su Corte de caja.
class Turno {
  const Turno(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  Dinero get fondoInicial => Dinero.deQuetzales(_json['fondoInicial'] as num);
  DateTime get abiertoEn => DateTime.parse(_json['abiertoEn'] as String);

  /// Fondo abierto menos lo que se quedó en el corte anterior, si no coinciden.
  Dinero? get diferenciaFondo =>
      _json['diferenciaFondo'] == null ? null : Dinero.deQuetzales(_json['diferenciaFondo'] as num);

  Map<String, Object?> aJson() => _json;
}

/// Lo que vendió un Cajero dentro del Turno.
class TotalPorCajero {
  const TotalPorCajero(this.usuarioId, this.nombre, this.ventas, this.total);
  final String usuarioId;
  final String nombre;
  final int ventas;
  final Dinero total;
}

class TotalPorMetodo {
  const TotalPorMetodo(this.metodo, this.total, this.operaciones);
  final String metodo;
  final Dinero total;
  final int operaciones;
}

/// El Corte de caja de un Turno. No se edita.
class Corte {
  const Corte(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get turnoId => _json['turnoId'] as String;
  DateTime get fechaHora => DateTime.parse(_json['fechaHora'] as String);
  DateTime? get abiertoEn => _json['abiertoEn'] == null ? null : DateTime.parse(_json['abiertoEn'] as String);
  Dinero get fondoInicial => Dinero.deQuetzales(_json['fondoInicial'] as num? ?? 0);
  Dinero get entradas => Dinero.deQuetzales(_json['entradas'] as num? ?? 0);
  Dinero get salidas => Dinero.deQuetzales(_json['salidas'] as num? ?? 0);

  /// Cuántas Ventas se anularon y por cuánto. No cuentan en el esperado.
  (int, Dinero) get anuladas {
    final a = _json['anuladas'] as Map<String, Object?>?;
    return a == null ? (0, Dinero.cero) : (a['cantidad'] as int, Dinero.deQuetzales(a['total'] as num));
  }

  /// El primer y el último número de Ticket del Turno.
  (String, String)? get rangoDeTickets {
    final primero = _json['primerTicket'] as String?;
    final ultimo = _json['ultimoTicket'] as String?;
    return primero == null || ultimo == null ? null : (primero, ultimo);
  }

  List<TotalPorCajero> get porCajero => [
        for (final c in (_json['porCajero'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
          TotalPorCajero(c['usuarioId'] as String, c['nombre'] as String, c['ventas'] as int, Dinero.deQuetzales(c['total'] as num)),
      ];

  Dinero get esperado => Dinero.deQuetzales(_json['esperado'] as num);
  Dinero get contado => Dinero.deQuetzales(_json['contado'] as num);
  Dinero get diferencia => Dinero.deQuetzales(_json['diferencia'] as num);
  Dinero get seQueda => Dinero.deQuetzales(_json['seQueda'] as num);

  /// Lo cobrado con cada método, con su número de operaciones.
  List<TotalPorMetodo> get porMetodo => [
        for (final m in (_json['porMetodo'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
          TotalPorMetodo(m['metodo'] as String, Dinero.deQuetzales(m['total'] as num), m['operaciones'] as int),
      ];

  /// Abonos de Fiado por método; los de efectivo ya están en el esperado.
  List<TotalPorMetodo> get abonosDeFiado => [
        for (final m in (_json['abonosDeFiado'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
          TotalPorMetodo(m['metodo'] as String, Dinero.deQuetzales(m['total'] as num), m['operaciones'] as int),
      ];

  /// Devoluciones del Turno por método; las de efectivo ya restaron al esperado.
  List<TotalPorMetodo> get devoluciones => [
        for (final m in (_json['devoluciones'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
          TotalPorMetodo(m['metodo'] as String, Dinero.deQuetzales(m['total'] as num), m['operaciones'] as int),
      ];

  /// Lo vendido al Fiado en el Turno: no es dinero, no suma al esperado.
  Dinero get vendidoAlFiado => Dinero.deQuetzales(_json['vendidoAlFiado'] as num? ?? 0);

  List<String> get ventasConComprobantePendiente =>
      (_json['ventasConComprobantePendiente'] as List<Object?>? ?? const []).cast<String>();

  ResultadoCorte get resultado => diferencia.esCero
      ? ResultadoCorte.cuadra
      : diferencia.esNegativo
          ? ResultadoCorte.faltante
          : ResultadoCorte.sobrante;

  Map<String, Object?> aJson() => _json;
}
