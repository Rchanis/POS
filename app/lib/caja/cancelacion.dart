import 'package:decimal/decimal.dart';

enum MotivoDeCancelar { noSeConsiguio, yaNoLoQuiere }

/// Qué pasa con el Anticipo de un Encargo que se cancela: regresa al Cliente, le queda a favor o se lo queda la tienda.
enum DestinoDelAnticipo { devolver, aFavor, quedarse }

/// Un Encargo que dejó de estar abierto sin entregarse. Lo entregado antes y su Venta no cambian.
class Cancelacion {
  const Cancelacion({
    required this.id,
    required this.motivo,
    required this.destino,
    required this.monto,
    required this.usuario,
    required this.canceladoEn,
  });

  factory Cancelacion.deJson(Map<String, dynamic> json) => Cancelacion(
    id: json['id'] as String,
    motivo: MotivoDeCancelar.values.byName(json['motivo'] as String),
    destino: switch (json['destino']) {
      final String destino => DestinoDelAnticipo.values.byName(destino),
      _ => null,
    },
    monto: Decimal.parse(json['monto'] as String),
    usuario: json['usuario'] as String,
    canceladoEn: DateTime.parse(json['canceladoEn'] as String),
  );

  final String id;
  final MotivoDeCancelar motivo;

  /// Nulo: el Cliente no había dejado nada.
  final DestinoDelAnticipo? destino;

  /// Lo que había dejado el Cliente.
  final Decimal monto;
  final String usuario;
  final DateTime canceladoEn;

  Map<String, dynamic> aJson() => {
    'id': id,
    'motivo': motivo.name,
    'destino': destino?.name,
    'monto': '$monto',
    'usuario': usuario,
    'canceladoEn': canceladoEn.toUtc().toIso8601String(),
  };
}
