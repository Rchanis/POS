import 'package:decimal/decimal.dart';

import 'cola.dart';
import 'dinero_del_viaje.dart';
import 'venta.dart';

enum MetodoDePago {
  efectivo,
  tarjeta,
  transferencia,

  /// No trae ni saca dinero: lo pasa entre un Encargo y el Saldo del Cliente.
  saldoAFavor;

  /// Los que mueven dinero de verdad.
  static const deDinero = [efectivo, tarjeta, transferencia];
}

/// La mitad, al centavo; el centavo impar va hacia arriba.
Decimal mitad(Decimal monto) => (monto * Decimal.parse('0.5')).round(scale: 2);

/// Dinero que un Cliente deja por un Encargo antes de recibirlo. No es Venta.
class Anticipo {
  const Anticipo({
    required this.id,
    required this.numero,
    required this.monto,
    required this.metodo,
    required this.usuario,
    required this.recibidoEn,
    required this.total,
    required this.dejado,
    this.referencia,
    this.fotoId,
    this.porSubir,
  });

  factory Anticipo.deJson(
    Map<String, dynamic> json, [
    OperacionPendiente? porSubir,
  ]) => Anticipo(
    id: json['id'] as String,
    numero: json['numero'] as String,
    monto: Decimal.parse(json['monto'] as String),
    metodo: MetodoDePago.values.byName(json['metodo'] as String),
    referencia: json['referencia'] as String?,
    fotoId: json['fotoId'] as String?,
    usuario: json['usuario'] as String,
    recibidoEn: DateTime.parse(json['recibidoEn'] as String),
    total: Decimal.parse(json['total'] as String),
    dejado: Decimal.parse(json['dejado'] as String),
    porSubir: porSubir,
  );

  /// Uno que falta por subir.
  factory Anticipo.deLaCola(OperacionPendiente op) => Anticipo.deJson({
    ...op.datos,
    'id': op.id,
    'usuario': op.usuario.nombre,
  }, op);

  final String id;

  /// En la serie de la Caja que lo recibió: C1-0042.
  final String numero;
  final Decimal monto;
  final MetodoDePago metodo;

  /// El Comprobante de pago: lo que se escribió, una foto o las dos cosas.
  final String? referencia;
  final String? fotoId;

  /// Quién lo recibió.
  final String usuario;
  final DateTime recibidoEn;

  /// Lo que valía lo pendiente del Encargo al recibirlo; su documento no cambia si después cambia el precio.
  final Decimal total;

  /// Lo dejado hasta ese momento, con este.
  final Decimal dejado;

  /// La operación que lo lleva al servidor, mientras siga en este dispositivo.
  final OperacionPendiente? porSubir;

  Map<String, dynamic> aJson() => {
    'id': id,
    'numero': numero,
    'monto': '$monto',
    'metodo': metodo.name,
    'referencia': referencia,
    'fotoId': fotoId,
    'usuario': usuario,
    'recibidoEn': recibidoEn.toUtc().toIso8601String(),
    'total': '$total',
    'dejado': '$dejado',
  };
}

/// El conteo que cierra un Turno. No se edita.
class CorteDeCaja {
  const CorteDeCaja({
    required this.id,
    required this.usuario,
    required this.cortadoEn,
    required this.esperado,
    required this.contado,
  });

  factory CorteDeCaja.deJson(Map<String, dynamic> json) => CorteDeCaja(
    id: json['id'] as String,
    usuario: json['usuario'] as String,
    cortadoEn: DateTime.parse(json['cortadoEn'] as String),
    esperado: Decimal.parse(json['esperado'] as String),
    contado: Decimal.parse(json['contado'] as String),
  );

  final String id;
  final String usuario;
  final DateTime cortadoEn;
  final Decimal esperado;
  final Decimal contado;

  /// Negativa: falta; positiva: sobra.
  Decimal get diferencia => contado - esperado;

  Map<String, dynamic> aJson() => {
    'id': id,
    'usuario': usuario,
    'cortadoEn': cortadoEn.toUtc().toIso8601String(),
    'esperado': '$esperado',
    'contado': '$contado',
  };
}

/// Lo que va de abrir la Caja con su Fondo inicial hasta su Corte.
class Turno {
  const Turno({
    required this.id,
    required this.usuario,
    required this.abiertoEn,
    required this.fondoInicial,
    this.anticipos = const [],
    this.salidas = const [],
    this.ventas = const [],
    this.devueltos = const [],
    this.corte,
  });

  factory Turno.deJson(Map<String, dynamic> json) => Turno(
    id: json['id'] as String,
    usuario: json['usuario'] as String,
    abiertoEn: DateTime.parse(json['abiertoEn'] as String),
    fondoInicial: Decimal.parse(json['fondoInicial'] as String),
    anticipos: [
      for (final a in json['anticipos'] as List)
        Anticipo.deJson(a as Map<String, dynamic>),
    ],
    salidas: [
      // Falta en lo que guardó una versión anterior de la app.
      for (final s in json['salidas'] as List? ?? const [])
        Salida.deJson(s as Map<String, dynamic>),
    ],
    ventas: [
      for (final v in json['ventas'] as List? ?? [])
        Venta.deJson(v as Map<String, dynamic>),
    ],
    devueltos: [
      for (final d in json['devueltos'] as List? ?? [])
        AnticipoDevuelto.deJson(d as Map<String, dynamic>),
    ],
    corte: switch (json['corte']) {
      final Map<String, dynamic> corte => CorteDeCaja.deJson(corte),
      _ => null,
    },
  );

  final String id;
  final String usuario;
  final DateTime abiertoEn;
  final Decimal fondoInicial;

  /// Todos los que recibió esta Caja en él, ya subidos o no.
  final List<Anticipo> anticipos;

  /// Las Salidas de efectivo de esta Caja en él, ya subidas o no.
  final List<Salida> salidas;

  /// Lo entregado en él, ya subido o no.
  final List<Venta> ventas;

  /// Lo que sobró de Anticipos y se devolvió en él, aunque se recibieran en otro.
  final List<AnticipoDevuelto> devueltos;

  /// Nulo: sigue abierto.
  final CorteDeCaja? corte;

  /// Cuántos Anticipos entraron con ese método y cuánto suman.
  (int, Decimal) recibido(MetodoDePago metodo) {
    final suyos = anticipos.where((a) => a.metodo == metodo);
    return (suyos.length, suyos.fold(Decimal.zero, (s, a) => s + a.monto));
  }

  Decimal get sacado => DineroDelViaje(salidas: salidas).efectivo;

  /// Cuántas Ventas se pagaron así, aunque fuera una parte, y cuánto suman, sin el vuelto.
  (int, Decimal) cobrado(FormaDePago forma) {
    final montos = [
      for (final v in ventas)
        if (v.pagado(forma) case final monto when monto > Decimal.zero) monto,
    ];
    return (montos.length, montos.fold(Decimal.zero, (s, m) => s + m));
  }

  (int, Decimal) devuelto(MetodoDePago metodo) {
    final suyos = devueltos.where((d) => d.metodo == metodo);
    return (suyos.length, suyos.fold(Decimal.zero, (s, d) => s + d.monto));
  }

  /// El efectivo que debe haber en la gaveta. No se muestra antes de guardar el conteo.
  /// El Anticipo que paga una Venta no cuenta aquí: ya contó en el Turno que lo recibió.
  Decimal get esperado =>
      fondoInicial +
      recibido(MetodoDePago.efectivo).$2 +
      cobrado(FormaDePago.efectivo).$2 -
      devuelto(MetodoDePago.efectivo).$2 -
      sacado;

  Turno con({
    List<Anticipo>? anticipos,
    List<Salida>? salidas,
    List<Venta>? ventas,
    List<AnticipoDevuelto>? devueltos,
    CorteDeCaja? corte,
  }) => Turno(
    id: id,
    usuario: usuario,
    abiertoEn: abiertoEn,
    fondoInicial: fondoInicial,
    anticipos: anticipos ?? this.anticipos,
    salidas: salidas ?? this.salidas,
    ventas: ventas ?? this.ventas,
    devueltos: devueltos ?? this.devueltos,
    corte: corte ?? this.corte,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'usuario': usuario,
    'abiertoEn': abiertoEn.toUtc().toIso8601String(),
    'fondoInicial': '$fondoInicial',
    'anticipos': [for (final a in anticipos) a.aJson()],
    'salidas': [for (final s in salidas) s.aJson()],
    'ventas': [for (final v in ventas) v.aJson()],
    'devueltos': [for (final d in devueltos) d.aJson()],
    'corte': corte?.aJson(),
  };
}

/// Este dispositivo como Caja de un Negocio: su serie, el último número que dio y su último Turno.
class CajaRegistrada {
  const CajaRegistrada({
    required this.id,
    required this.nombre,
    required this.serie,
    this.ultimoNumero = 0,
    this.turno,
  });

  factory CajaRegistrada.deJson(Map<String, dynamic> json) => CajaRegistrada(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    serie: json['serie'] as String,
    ultimoNumero: json['ultimoNumero'] as int? ?? 0,
    turno: switch (json['turno']) {
      final Map<String, dynamic> turno => Turno.deJson(turno),
      _ => null,
    },
  );

  final String id;
  final String nombre;
  final String serie;
  final int ultimoNumero;

  /// El abierto o, si no hay, el último que se cortó.
  final Turno? turno;

  /// El de su último documento: C1-0042.
  String get numero => '$serie-${'$ultimoNumero'.padLeft(4, '0')}';

  CajaRegistrada con({int? ultimoNumero, Turno? turno}) => CajaRegistrada(
    id: id,
    nombre: nombre,
    serie: serie,
    ultimoNumero: ultimoNumero ?? this.ultimoNumero,
    turno: turno ?? this.turno,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'serie': serie,
    'ultimoNumero': ultimoNumero,
    'turno': turno?.aJson(),
  };
}
