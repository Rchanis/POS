import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';

/// No hay Turno abierto: hay que pedir el Fondo inicial y abrirlo antes de vender.
class SinTurnoAbierto implements Exception {
  const SinTurnoAbierto();
}

/// La Caja ya tiene un Turno abierto.
class TurnoYaAbierto implements Exception {
  const TurnoYaAbierto();
}

/// La Cantidad no es válida para la unidad (decimales de más) o es cero.
class CantidadNoPermitida implements Exception {
  const CantidadNoPermitida();
}

class VentaVacia implements Exception {
  const VentaVacia();
}

/// Lo pagado no alcanza para el total.
class PagoInsuficiente implements Exception {
  const PagoInsuficiente(this.falta);
  final Dinero falta;
}

/// Una línea de la Venta en curso.
class LineaEnCurso {
  LineaEnCurso({required this.producto, required this.cantidad});

  final Producto producto;
  Cantidad cantidad;

  String get descripcion => producto.nombre;
  Unidad get unidad => producto.unidadBase;
  Dinero get precio => producto.precio ?? Dinero.cero;
  Dinero get total => Precio.totalLinea(cantidad, precio);
}

/// La Venta que el Cajero está armando, antes de cobrar.
class VentaEnCurso {
  final lineas = <LineaEnCurso>[];

  Dinero get total => lineas.fold(Dinero.cero, (suma, l) => suma + l.total);
}

/// Cómo se paga una parte de la Venta.
class Pago {
  const Pago({required this.metodo, required this.monto, this.recibido});

  /// En efectivo: [recibido] es lo que entrega el Cliente; el monto aplicado se calcula al cobrar.
  factory Pago.efectivo(Dinero recibido) => Pago(metodo: metodoEfectivo, monto: recibido, recibido: recibido);

  factory Pago.deJson(Map<String, Object?> j) => Pago(
        metodo: j['metodo'] as String,
        monto: Dinero.deQuetzales(j['monto'] as num),
        recibido: j['recibido'] == null ? null : Dinero.deQuetzales(j['recibido'] as num),
      );

  static const metodoEfectivo = 'Efectivo';

  final String metodo;
  final Dinero monto;
  final Dinero? recibido;

  Map<String, Object?> aJson() =>
      {'metodo': metodo, 'monto': monto.quetzales, 'recibido': recibido?.quetzales, 'comprobante': null};
}

/// Una Venta cobrada y guardada en la Caja. Se guarda como JSON tal cual se sube al servidor.
class Venta {
  const Venta(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get numero => _json['numero'] as String;
  String get estado => _json['estado'] as String;
  String get turnoId => _json['turnoId'] as String;
  DateTime get fechaHora => DateTime.parse(_json['fechaHora'] as String);
  Dinero get total => Dinero.deQuetzales(_json['total'] as num);
  Dinero get vuelto => Dinero.deQuetzales(_json['vuelto'] as num);
  List<Pago> get pagos => [for (final p in (_json['pagos'] as List<Object?>)) Pago.deJson(p as Map<String, Object?>)];

  Map<String, Object?> aJson() => _json;
}
