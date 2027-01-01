import 'package:decimal/decimal.dart';

import 'api.dart';
import 'base_local.dart';
import 'caja.dart';
import 'cola.dart';
import 'id.dart';
import 'lista_de_compras.dart';
import 'revision_de_precios.dart';

/// Efectivo que se sacó de la gaveta para un Viaje. Con él se pagan las compras y los gastos.
class Salida {
  const Salida({required this.id, required this.monto, required this.en});

  factory Salida.deJson(Map<String, dynamic> json) => Salida(
    id: json['id'] as String,
    monto: Decimal.parse(json['monto'] as String),
    en: DateTime.parse(json['en'] as String),
  );

  final String id;
  final Decimal monto;
  final DateTime en;

  Map<String, dynamic> aJson() => {
    'id': id,
    'monto': '$monto',
    'en': en.toUtc().toIso8601String(),
  };
}

/// Algo que se pagó en el Viaje y no es mercadería. No cambia ningún Costo ni la gaveta.
class Gasto {
  const Gasto({
    required this.id,
    required this.motivo,
    required this.monto,
    required this.en,
  });

  factory Gasto.deJson(Map<String, dynamic> json) => Gasto(
    id: json['id'] as String,
    motivo: json['motivo'] as String,
    monto: Decimal.parse(json['monto'] as String),
    en: DateTime.parse(json['en'] as String),
  );

  final String id;
  final String motivo;
  final Decimal monto;
  final DateTime en;

  Map<String, dynamic> aJson() => {
    'id': id,
    'motivo': motivo,
    'monto': '$monto',
    'en': en.toUtc().toIso8601String(),
  };
}

/// El de un Viaje.
class DineroDelViaje {
  const DineroDelViaje({this.salidas = const [], this.gastos = const []});

  factory DineroDelViaje.deJson(Map<String, dynamic> json) => DineroDelViaje(
    salidas: [
      for (final s in json['salidas'] as List)
        Salida.deJson(s as Map<String, dynamic>),
    ],
    gastos: [
      for (final g in json['gastos'] as List)
        Gasto.deJson(g as Map<String, dynamic>),
    ],
  );

  final List<Salida> salidas;
  final List<Gasto> gastos;

  Decimal get efectivo => _suma(salidas.map((s) => s.monto));
  Decimal get gastado => _suma(gastos.map((g) => g.monto));

  /// Repetir uno no lo cuenta dos veces.
  DineroDelViaje conSalida(Salida salida) => DineroDelViaje(
    salidas: [
      for (final s in salidas)
        if (s.id != salida.id) s,
      salida,
    ],
    gastos: gastos,
  );

  DineroDelViaje conGasto(Gasto gasto) => DineroDelViaje(
    salidas: salidas,
    gastos: [...sinGasto(gasto.id).gastos, gasto],
  );

  DineroDelViaje sinGasto(String id) => DineroDelViaje(
    salidas: salidas,
    gastos: [
      for (final g in gastos)
        if (g.id != id) g,
    ],
  );

  Map<String, dynamic> aJson() => {
    'salidas': [for (final s in salidas) s.aJson()],
    'gastos': [for (final g in gastos) g.aJson()],
  };
}

/// Lo que se espera ganar con un Viaje, abierto o cerrado, cuando todo se entregue y se venda.
/// Lo que no tiene precio no cuenta en nada.
class ResumenDelViaje {
  factory ResumenDelViaje(
    Iterable<(Revision, bool paraLaTienda)> comprado,
    DineroDelViaje dinero,
  ) {
    Decimal ganancia(bool deLaTienda) => _suma([
      for (final (revision, paraLaTienda) in comprado)
        if (paraLaTienda == deLaTienda) ?revision.ganancia,
    ]);
    return ResumenDelViaje._(
      comprado: _suma([for (final (r, _) in comprado) ?r.totalPagado]),
      deEncargos: ganancia(false),
      deLaTienda: ganancia(true),
      gastos: dinero.gastado,
      sinPrecio: comprado.where((c) => c.$1.pagado == null).length,
    );
  }

  const ResumenDelViaje._({
    required this.comprado,
    required this.deEncargos,
    required this.deLaTienda,
    required this.gastos,
    required this.sinPrecio,
  });

  /// Lo que se pagó por las cosas.
  final Decimal comprado;
  final Decimal deEncargos;
  final Decimal deLaTienda;
  final Decimal gastos;

  /// Cuántas cosas todavía no tienen precio.
  final int sinPrecio;

  /// Negativa si se pierde.
  Decimal get ganancia => deEncargos + deLaTienda - gastos;
}

/// Una cosa de un Viaje cerrado, con las cifras de ese momento.
class CosaRecibida {
  const CosaRecibida({
    required this.nombre,
    required this.paraLaTienda,
    required this.revision,
  });

  factory CosaRecibida.deJson(Map<String, dynamic> json) => CosaRecibida(
    nombre: json['nombre'] as String,
    paraLaTienda: json['paraLaTienda'] as bool,
    revision: Revision(
      cantidad: Decimal.parse(json['cantidad'] as String),
      precioDeVenta: Decimal.parse(json['precioDeVenta'] as String),
      pagado: switch (json['costo']) {
        final String costo => Decimal.parse(costo),
        _ => null,
      },
    ),
  );

  final String nombre;
  final bool paraLaTienda;
  final Revision revision;
}

/// Uno ya cerrado.
class ViajeAnterior {
  const ViajeAnterior({
    required this.id,
    required this.llegoEl,
    required this.cosas,
    required this.dinero,
  });

  factory ViajeAnterior.deJson(Map<String, dynamic> json) => ViajeAnterior(
    id: json['id'] as String,
    llegoEl: DateTime.parse(json['llegoEl'] as String),
    cosas: [
      for (final c in json['cosas'] as List)
        CosaRecibida.deJson(c as Map<String, dynamic>),
    ],
    dinero: DineroDelViaje.deJson(json['dinero'] as Map<String, dynamic>),
  );

  final String id;
  final DateTime llegoEl;
  final List<CosaRecibida> cosas;
  final DineroDelViaje dinero;

  ResumenDelViaje get resumen =>
      ResumenDelViaje(cosas.map((c) => (c.revision, c.paraLaTienda)), dinero);
}

/// La parte de la API del dinero del Viaje. Solo el Dueño. La Salida de efectivo sube por la cola.
abstract interface class ApiDeDinero {
  /// Los últimos 50, del más nuevo al más viejo.
  Future<List<ViajeAnterior>> viajesAnteriores(Usuario usuario);

  /// Con conexión. Repetirlo no cambia nada.
  Future<void> anotarGasto(OperacionPendiente gasto);

  /// Repetirlo no cambia nada.
  Future<void> quitarGasto(Usuario usuario, String id);
}

/// La parte de [ApiDeDinero] de ApiHttp.
mixin ApiDeDineroHttp implements ApiDeDinero {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<List<ViajeAnterior>> viajesAnteriores(Usuario usuario) async => [
    for (final v in await delNegocio(usuario, 'GET', 'viajes') as List)
      ViajeAnterior.deJson(v as Map<String, dynamic>),
  ];

  @override
  Future<void> anotarGasto(OperacionPendiente gasto) =>
      delNegocio(gasto.usuario, 'PUT', 'gastos/${gasto.id}', gasto.datos);

  @override
  Future<void> quitarGasto(Usuario usuario, String id) =>
      delNegocio(usuario, 'DELETE', 'gastos/$id');
}

/// Lo que se sabe aquí del dinero de los Viajes. La Salida de efectivo la hace TurnosDeCaja, que es quien
/// lleva la gaveta. Trae ganancias: para un Cajero no hay nada.
class DineroDeCaja {
  DineroDeCaja(this._caja, this._api, this._base, this._avisar) {
    for (final tipo in const [tipoSalida, tipoGasto]) {
      _caja.cola.alSubir[tipo] = _recordar;
    }
  }

  static const tipoSalida = 'salida_de_efectivo';
  static const tipoGasto = 'gasto';
  static final _maximo = Decimal.fromInt(1000000000);

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;
  final void Function() _avisar;

  void _recordar(OperacionPendiente op) =>
      _cambiarGuardado(op.usuario, (datos) => _con(datos, op));

  /// El del Viaje abierto: lo que bajó más lo hecho en este dispositivo.
  DineroDelViaje get delAbierto {
    final datos = _caja.compras.datos;
    if (datos == null) return const DineroDelViaje();
    return [
      // Una Salida que no subió sí salió de la gaveta: se sigue viendo.
      ..._caja.cola.de(tipoSalida),
      for (final op in _caja.cola.de(tipoGasto))
        if (!_fallo(op)) op,
    ].fold(datos, _con).dinero;
  }

  ResumenDelViaje get resumen => ResumenDelViaje([
    for (final c in _caja.compras.cosas)
      if (c.comprada) (c.revision, !c.delCliente),
  ], delAbierto);

  /// Con lo de [op], si es de ese Viaje. Sin viajeId todavía no se veía ninguno: al bajar se sabrá de cuál es.
  static DatosDeLista _con(DatosDeLista datos, OperacionPendiente op) {
    final viajeId = op.datos['viajeId'];
    if (viajeId != null && viajeId != datos.viajeId) return datos;
    final json = {...op.datos, 'id': op.id};
    return datos.conDinero(
      op.tipo == tipoSalida
          ? datos.dinero.conSalida(Salida.deJson(json))
          : datos.dinero.conGasto(Gasto.deJson(json)),
    );
  }

  static bool _fallo(OperacionPendiente op) =>
      op.rechazo != null && op.rechazo != fallaDelServidor;

  /// Los que el servidor no aceptó, aunque Compras ya esté apagada. Se quitan con [quitarGasto].
  List<OperacionPendiente> get gastosFallidos => [
    if (_caja.usuario?.esDueno ?? false)
      for (final op in _caja.cola.de(tipoGasto))
        if (_fallo(op)) op,
  ];

  /// En ese Viaje, abierto o ya cerrado; nulo si todavía no se ve ninguno. Con conexión puede lanzar [Rechazo] y no
  /// queda nada; sin ella queda en la cola.
  Future<void> anotarGasto(
    String motivo,
    Decimal monto, {
    required String? viajeId,
  }) async {
    final limpio = motivo.trim();
    revisarMonto(monto);
    if (limpio.isEmpty || limpio.length > 100) {
      throw const Rechazo('datos_invalidos');
    }
    final gasto = Gasto(
      id: nuevoId(),
      motivo: limpio,
      monto: monto,
      en: DateTime.now(),
    );
    final op = OperacionPendiente(
      id: gasto.id,
      usuario: _caja.usuario!,
      tipo: tipoGasto,
      datos: {...gasto.aJson()..remove('id'), 'viajeId': viajeId},
    );
    await _caja.cola.hacer(
      op,
      ruta: () async {
        await _api.anotarGasto(op);
        _recordar(op);
      },
    );
  }

  /// Pide conexión, menos para uno que el servidor no aceptó.
  Future<void> quitarGasto(String id) async {
    final usuario = _caja.usuario!;
    OperacionPendiente? enLaCola() =>
        _caja.cola.de(tipoGasto).where((op) => op.id == id).firstOrNull;
    if (enLaCola() != null) await _caja.sincronizar();
    switch (enLaCola()) {
      case final op? when _fallo(op):
        return _caja.cola.descartar(id);
      case _?:
        throw const SinConexion();
      case null:
    }
    await _api.quitarGasto(usuario, id);
    _cambiarGuardado(usuario, (d) => d.conDinero(d.dinero.sinGasto(id)));
    _avisar();
  }

  /// Pide conexión: con lo de este dispositivo ya en el servidor.
  Future<List<ViajeAnterior>> anteriores() async {
    final usuario = _caja.usuario!;
    if (_caja.cola.hayPorSubir) await _caja.sincronizar();
    return _api.viajesAnteriores(usuario);
  }

  /// En la copia de quien lo hizo y en la de quien está, si son Dueños.
  void _cambiarGuardado(
    Usuario usuario,
    DatosDeLista Function(DatosDeLista datos) cambio,
  ) {
    for (final u in {usuario, ?_caja.usuario}) {
      if (!u.esDueno || u.negocioId != usuario.negocioId) continue;
      if (_base.listaDeCompras(u) case final datos?) {
        _caja.compras.guardar(u, cambio(datos));
      }
    }
  }

  /// Más de cero y en centavos.
  static void revisarMonto(Decimal monto) {
    if (monto <= Decimal.zero ||
        monto >= _maximo ||
        monto.round(scale: 2) != monto) {
      throw const Rechazo('datos_invalidos');
    }
  }
}

Decimal _suma(Iterable<Decimal> montos) =>
    montos.fold(Decimal.zero, (suma, monto) => suma + monto);
