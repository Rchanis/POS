import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'cola.dart';
import 'encargo.dart';

/// Cómo se paga una Venta: con dinero, con el Anticipo que ya se había dejado o quedando a deber.
enum FormaDePago {
  anticipo,
  efectivo,
  tarjeta,
  transferencia,
  fiado;

  /// El método con el que entra dinero; nulo si no entra.
  MetodoDePago? get metodo => MetodoDePago.values.asNameMap()[name];
}

class Pago {
  const Pago({
    required this.forma,
    required this.monto,
    this.recibido,
    this.referencia,
    this.fotoId,
  });

  factory Pago.deJson(Map<String, dynamic> json) => Pago(
    forma: FormaDePago.values.byName(json['forma'] as String),
    monto: Decimal.parse(json['monto'] as String),
    recibido: switch (json['recibido']) {
      final String recibido => Decimal.parse(recibido),
      _ => null,
    },
    referencia: json['referencia'] as String?,
    fotoId: json['fotoId'] as String?,
  );

  final FormaDePago forma;

  /// Lo que paga la Venta, sin el vuelto.
  final Decimal monto;

  /// Solo en efectivo: lo que entregó el Cliente, antes del vuelto.
  final Decimal? recibido;

  /// El Comprobante de pago: lo que se escribió, una foto o las dos cosas.
  final String? referencia;
  final String? fotoId;

  Map<String, dynamic> aJson() => {
    'forma': forma.name,
    'monto': '$monto',
    'recibido': recibido?.toString(),
    'referencia': referencia,
    'fotoId': fotoId,
  };
}

/// Una cosa del Encargo como se vendió; su [precio] ya no cambia.
class LineaVendida {
  const LineaVendida({
    required this.id,
    required this.descripcion,
    required this.cantidad,
    required this.precio,
    this.repetida = false,
  });

  factory LineaVendida.deJson(Map<String, dynamic> json) => LineaVendida(
    id: json['id'] as String,
    descripcion: json['descripcion'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    precio: Decimal.parse(json['precio'] as String),
    repetida: json['repetida'] as bool? ?? false,
  );

  final String id;
  final String descripcion;
  final Decimal cantidad;
  final Decimal precio;

  /// Otra Caja ya la había entregado sin conexión. Lo dice el servidor.
  final bool repetida;

  Decimal get total => (cantidad * precio).round(scale: 2);

  Map<String, dynamic> aJson() => {
    'id': id,
    'descripcion': descripcion,
    'cantidad': '$cantidad',
    'precio': '$precio',
    'repetida': repetida,
  };
}

/// Un Cliente se llevó lo apartado de su Encargo. Es por el total entregado.
class Venta {
  const Venta({
    required this.id,
    required this.numero,
    required this.usuario,
    required this.vendidaEn,
    required this.lineas,
    required this.pagos,
    required this.anticipoUsado,
    this.saldoNuevo,
    this.porSubir,
  });

  factory Venta.deJson(
    Map<String, dynamic> json, [
    OperacionPendiente? porSubir,
  ]) => Venta(
    id: json['id'] as String,
    numero: json['numero'] as String,
    usuario: json['usuario'] as String,
    vendidaEn: DateTime.parse(json['vendidaEn'] as String),
    lineas: [
      for (final l in json['lineas'] as List)
        LineaVendida.deJson(l as Map<String, dynamic>),
    ],
    pagos: [
      for (final p in json['pagos'] as List)
        Pago.deJson(p as Map<String, dynamic>),
    ],
    anticipoUsado: Decimal.parse(json['anticipoUsado'] as String),
    saldoNuevo: switch (json['saldoNuevo']) {
      final String saldo => Decimal.parse(saldo),
      _ => null,
    },
    porSubir: porSubir,
  );

  /// Una que falta por subir.
  factory Venta.deLaCola(OperacionPendiente op) => Venta.deJson({
    ...op.datos,
    'id': op.id,
    'usuario': op.usuario.nombre,
  }, op);

  final String id;

  /// El de su Ticket, en la serie de la Caja.
  final String numero;
  final String usuario;
  final DateTime vendidaEn;
  final List<LineaVendida> lineas;
  final List<Pago> pagos;

  /// Lo que salió de lo dejado en el Encargo. Negativo si otra Caja ya había entregado lo mismo: lo que se pagó por
  /// ello otra vez es dinero del Cliente.
  final Decimal anticipoUsado;

  /// El del Cliente después de esta Venta, si hubo Fiado.
  final Decimal? saldoNuevo;

  /// La operación que la lleva al servidor, mientras siga en este dispositivo.
  final OperacionPendiente? porSubir;

  Decimal get total => lineas.fold(Decimal.zero, (s, l) => s + l.total);

  bool get repetida => lineas.any((l) => l.repetida);

  Decimal pagado(FormaDePago forma) => pagos
      .where((p) => p.forma == forma)
      .fold(Decimal.zero, (s, p) => s + p.monto);

  /// Nulo si no se escribió cuánto entregó el Cliente.
  Decimal? get vuelto => pagos
      .where((p) => p.recibido != null)
      .map((p) => p.recibido! - p.monto)
      .firstOrNull;

  Map<String, dynamic> aJson() => {
    'id': id,
    'numero': numero,
    'usuario': usuario,
    'vendidaEn': vendidaEn.toUtc().toIso8601String(),
    'lineas': [for (final l in lineas) l.aJson()],
    'pagos': [for (final p in pagos) p.aJson()],
    'anticipoUsado': '$anticipoUsado',
    'saldoNuevo': saldoNuevo?.toString(),
  };
}

/// Lo que sobró de los Anticipos de un Encargo y regresó al Cliente.
class AnticipoDevuelto {
  const AnticipoDevuelto({
    required this.id,
    required this.monto,
    required this.metodo,
    required this.usuario,
    required this.devueltoEn,
    this.porSubir,
  });

  factory AnticipoDevuelto.deJson(
    Map<String, dynamic> json, [
    OperacionPendiente? porSubir,
  ]) => AnticipoDevuelto(
    id: json['id'] as String,
    monto: Decimal.parse(json['monto'] as String),
    metodo: MetodoDePago.values.byName(json['metodo'] as String),
    usuario: json['usuario'] as String,
    devueltoEn: DateTime.parse(json['devueltoEn'] as String),
    porSubir: porSubir,
  );

  /// Uno que falta por subir: el de una devolución o el que va con su Venta. Nulo si esa Venta no devolvió nada.
  static AnticipoDevuelto? deLaCola(OperacionPendiente op) {
    final datos = op.tipo == 'venta'
        ? op.datos['devuelto'] as Map<String, dynamic>?
        : {...op.datos, 'id': op.id};
    return datos == null
        ? null
        : AnticipoDevuelto.deJson({
            'devueltoEn': op.datos['vendidaEn'],
            ...datos,
            'usuario': op.usuario.nombre,
          }, op);
  }

  final String id;
  final Decimal monto;
  final MetodoDePago metodo;
  final String usuario;
  final DateTime devueltoEn;
  final OperacionPendiente? porSubir;

  Map<String, dynamic> aJson() => {
    'id': id,
    'monto': '$monto',
    'metodo': metodo.name,
    'usuario': usuario,
    'devueltoEn': devueltoEn.toUtc().toIso8601String(),
  };
}

/// Lo que se cobra al entregar unas cosas de un Encargo.
class CuentaDeEntrega {
  const CuentaDeEntrega({
    required this.total,
    required this.anticipo,
    required this.sobra,
    required this.quedan,
  });

  final Decimal total;

  /// Lo que se usa de lo dejado: todo lo que quepa, antes de cobrar el resto.
  final Decimal anticipo;

  /// Lo que hay que devolver porque con esto se cierra el Encargo.
  final Decimal sobra;

  /// Lo que sigue abierto.
  final List<LineaDeEncargo> quedan;

  Decimal get aCobrar => total - anticipo;
}
