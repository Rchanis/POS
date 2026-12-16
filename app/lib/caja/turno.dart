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

/// El Corte de caja de un Turno. No se edita.
class Corte {
  const Corte(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get turnoId => _json['turnoId'] as String;
  Dinero get esperado => Dinero.deQuetzales(_json['esperado'] as num);
  Dinero get contado => Dinero.deQuetzales(_json['contado'] as num);
  Dinero get diferencia => Dinero.deQuetzales(_json['diferencia'] as num);
  Dinero get seQueda => Dinero.deQuetzales(_json['seQueda'] as num);

  ResultadoCorte get resultado => diferencia.esCero
      ? ResultadoCorte.cuadra
      : diferencia.esNegativo
          ? ResultadoCorte.faltante
          : ResultadoCorte.sobrante;

  Map<String, Object?> aJson() => _json;
}
