import 'package:decimal/decimal.dart';

import 'encargo.dart';

/// De dónde sale el precio con el que se compara lo pagado.
enum Referencia { confirmado, ultimoPrecio, costoEstimado }

/// Qué cambió y cuánto se gana con una cosa comprada. Solo hace la cuenta con lo que recibe:
/// no sabe de qué Viaje es ni si sigue abierto.
class Revision {
  const Revision({
    required this.cantidad,
    required this.precioDeVenta,
    this.pagado,
    this.anterior,
  });

  final Decimal cantidad;

  /// Por cada uno, lo que paga el Cliente.
  final Decimal precioDeVenta;

  /// Por cada uno. Nulo: todavía falta escribirlo.
  final Decimal? pagado;

  /// Por cada uno, el precio con el que se compara. Nulo: no hay ninguno.
  final Decimal? anterior;

  /// Cuánto subió cada uno; negativo si bajó. Nulo si falta alguno de los dos precios.
  Decimal? get cambio => switch ((pagado, anterior)) {
    (final pagado?, final anterior?) => pagado - anterior,
    _ => null,
  };

  /// Con el precio de ahora.
  Decimal? get ganancia => gananciaCon(precioDeVenta);

  /// Por toda la Cantidad, si cada uno se vendiera a [precio]; negativa si se pierde. Nulo si falta lo pagado.
  /// Lo que se cobra menos lo que se pagó, los dos al centavo.
  Decimal? gananciaCon(Decimal precio) => switch (pagado) {
    final pagado? => _total(precio) - _total(pagado),
    null => null,
  };

  /// Por toda la Cantidad, al centavo. Nulo si falta escribirlo.
  Decimal? get totalPagado => switch (pagado) {
    final pagado? => _total(pagado),
    null => null,
  };

  /// Nulo si falta lo pagado o el [porcentaje].
  Decimal? sugerido(Decimal? porcentaje) => switch ((pagado, porcentaje)) {
    (final pagado?, final porcentaje?) => precioSugerido(pagado, porcentaje),
    _ => null,
  };

  Decimal _total(Decimal cadaUno) => (cantidad * cadaUno).round(scale: 2);
}

/// Un precio al Cliente que el Dueño escribió y todavía no guarda. No cambia el precio:
/// se recuerda en el dispositivo mientras le pregunta al Cliente.
class PrecioPropuesto {
  const PrecioPropuesto({required this.precio, required this.sobre});

  factory PrecioPropuesto.deJson(Map<String, dynamic> json) => PrecioPropuesto(
    precio: Decimal.parse(json['precio'] as String),
    sobre: Decimal.parse(json['sobre'] as String),
  );

  final Decimal precio;

  /// El precio al Cliente que se veía al escribirlo.
  final Decimal sobre;

  Map<String, dynamic> aJson() => {'precio': '$precio', 'sobre': '$sobre'};
}
