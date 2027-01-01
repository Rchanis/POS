import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'base_local.dart';
import 'caja.dart';
import 'cancelacion.dart';
import 'cola.dart';
import 'encargo.dart';
import 'id.dart';
import 'venta.dart';

/// La parte de la API que cancela.
abstract interface class ApiDeCancelaciones {
  /// Devuelve cómo quedaron los dos. Repetirla no hace nada.
  Future<(Encargo, Cliente)> cancelar(OperacionPendiente cancelacion);
}

/// La parte de [ApiDeCancelaciones] de ApiHttp.
mixin ApiDeCancelacionesHttp implements ApiDeCancelaciones {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<(Encargo, Cliente)> cancelar(OperacionPendiente cancelacion) async {
    final json = await delNegocio(
      cancelacion.usuario,
      'PUT',
      'cancelaciones/${cancelacion.id}',
      cancelacion.datos,
    ) as Map<String, dynamic>;
    return (
      Encargo.deJson(json['encargo'] as Map<String, dynamic>),
      Cliente.deJson(json['cliente'] as Map<String, dynamic>),
    );
  }
}

/// La parte de la [Caja] que cancela Encargos y usa el Saldo a favor en otro. Las dos piden conexión.
///
/// Al revés que una entrega, aquí nada cambia en el dispositivo hasta que el servidor dice que sí: todavía nadie ha
/// devuelto nada. Si se pierde la respuesta, la operación espera en la cola y se repite sola con el mismo id hasta saber
/// qué pasó ([porConfirmar]). Mientras tanto ese Encargo no se mueve, y si iba a salir dinero tampoco se hace el Corte.
class CancelacionesDeCaja {
  CancelacionesDeCaja(this._caja, this._api, this._base);

  /// Antes de subir nada: lo que quedó por confirmar cuando se cerró la app se aplica al contestar el servidor.
  void abrir() {
    _caja.cola.alSubir[_cancelacion] = _cancelada;
    _caja.cola.alSubir[_conSaldo] = _recibido;
  }

  static const _cancelacion = 'cancelacion';
  static const _conSaldo = 'anticipo_con_saldo_a_favor';

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;

  List<OperacionPendiente> get _todas => [
    ..._caja.cola.de(_cancelacion),
    ..._caja.cola.de(_conSaldo),
  ];

  static bool _sinRespuesta(OperacionPendiente op) =>
      op.rechazo == null || op.rechazo == fallaDelServidor;

  /// Lo pedido para ese Encargo que no se sabe si se guardó. Nulo: nada.
  OperacionPendiente? porConfirmar(String encargoId) => _todas
      .where((op) => op.datos['encargoId'] == encargoId && _sinRespuesta(op))
      .firstOrNull;

  /// Se perdió la respuesta de una cancelación que saca dinero de ese Turno.
  bool esperaDineroDe(String turnoId) => _caja.cola
      .de(_cancelacion)
      .any(
        (op) =>
            _sinRespuesta(op) &&
            op.datos['turnoId'] == turnoId &&
            _devueltos(op).any((d) => d.metodo != MetodoDePago.saldoAFavor),
      );

  /// Se perdió la respuesta y al repetirlas el servidor dijo que no: no pasó nada, y se pueden quitar.
  List<OperacionPendiente> get rechazadas => [
    for (final op in _todas)
      if (!_sinRespuesta(op)) op,
  ];

  void descartar(OperacionPendiente op) {
    if (op.tipo == _conSaldo) _liberarNumero(op);
    _caja.cola.descartar(op.id);
  }

  /// Cancela lo que siga abierto de [visto], el Encargo como se veía al decidir; si ya cambió, se rechaza. El [destino]
  /// solo cuenta si el Cliente dejó algo. Lo devuelto va como lo pagó o todo [enEfectivo].
  ///
  /// Falso: se perdió la respuesta y queda [porConfirmar]. Lanza [SinConexion] si no se llegó a pedir.
  Future<bool> cancelar(
    Encargo visto, {
    required MotivoDeCancelar motivo,
    DestinoDelAnticipo? destino,
    bool enEfectivo = false,
  }) async {
    final usuario = _caja.usuario!;
    final encargo = await _alDia(visto.id);
    if (!usuario.esDueno && encargo.dejado != Decimal.zero) {
      throw const Rechazo('cancelar_pide_dueno');
    }
    final repartido = encargo.comoLoPago;
    if (!_iguales(_abiertas(visto), _abiertas(encargo)) ||
        visto.dejado != encargo.dejado ||
        !_iguales(visto.comoLoPago, repartido)) {
      throw const Rechazo('encargo_cambio');
    }
    final monto = repartido.values.fold(Decimal.zero, (s, m) => s + m);
    final hay = monto > Decimal.zero;
    if (hay && destino == null) throw const Rechazo('datos_invalidos');
    final devueltos = switch (destino) {
      _ when !hay => const <MetodoDePago, Decimal>{},
      DestinoDelAnticipo.aFavor => {MetodoDePago.saldoAFavor: monto},
      DestinoDelAnticipo.devolver =>
        enEfectivo ? {MetodoDePago.efectivo: monto} : repartido,
      _ => const <MetodoDePago, Decimal>{},
    };
    final turno = _caja.turnos.abierto;
    if (devueltos.keys.any((m) => m != MetodoDePago.saldoAFavor)) {
      if (turno == null) throw const Rechazo('sin_turno');
      final efectivo = devueltos[MetodoDePago.efectivo] ?? Decimal.zero;
      if (turno.esperado < efectivo) throw const Rechazo('sin_efectivo');
    }

    final ahora = DateTime.now();
    final op = _caja.turnos.operacion(
      nuevoId(),
      _cancelacion,
      {
        'encargoId': encargo.id,
        'clienteId': encargo.clienteId,
        'turnoId': turno?.id,
        'motivo': motivo.name,
        'destino': hay ? destino!.name : null,
        'monto': '$monto',
        'lineas': [..._abiertas(encargo).keys],
        'devueltos': [
          for (final MapEntry(key: metodo, value: monto) in devueltos.entries)
            {'id': nuevoId(), 'monto': '$monto', 'metodo': metodo.name},
        ],
        'canceladoEn': ahora.toUtc().toIso8601String(),
        'fecha': ahora.toIso8601String().substring(0, 10),
      },
      despuesDe: [encargo.id, ?turno?.id],
    );
    _revisarQueNoEspere(op);
    await _caja.cola.hacer(
      op,
      ruta: () async {
        final (encargo, cliente) = await _api.cancelar(op);
        _cancelada(op);
        _caja.encargos.recordar(usuario, encargo);
        _caja.encargos.recordarCliente(usuario.negocioId, cliente);
      },
    );
    return !_sigue(op);
  }

  /// Pasa [monto] del Saldo a favor del Cliente a otro de sus Encargos. Lleva número, pero no entra dinero: no está en el
  /// Turno ni en el Corte. Nulo: se perdió la respuesta y queda [porConfirmar].
  Future<Anticipo?> usarSaldoAFavor(String encargoId, Decimal monto) async {
    final usuario = _caja.usuario!;
    final encargo = await _alDia(encargoId);
    if (monto <= Decimal.zero || monto.round(scale: 2) != monto) {
      throw const Rechazo('datos_invalidos');
    }
    if (monto > encargo.falta) throw const Rechazo('anticipo_de_mas');
    final cliente = _caja.encargos.cliente(encargo.clienteId);
    if (cliente == null || monto > cliente.aFavor) {
      throw const Rechazo('saldo_a_favor_no_alcanza');
    }
    late Anticipo anticipo;
    final op = _caja.turnos.guardar((caja) {
      final turno = _caja.turnos.abiertoEn(caja);
      if (turno == null) throw const Rechazo('sin_turno');
      final conNumero = caja.con(ultimoNumero: caja.ultimoNumero + 1);
      anticipo = Anticipo(
        id: nuevoId(),
        numero: conNumero.numero,
        monto: monto,
        metodo: MetodoDePago.saldoAFavor,
        usuario: usuario.nombre,
        recibidoEn: DateTime.now(),
        total: encargo.totalPorEntregar,
        dejado: encargo.dejado + monto,
      );
      final op = _caja.turnos.operacion(
        anticipo.id,
        _conSaldo,
        {
          ...anticipo.aJson()
            ..remove('id')
            ..remove('usuario'),
          'encargoId': encargoId,
          'clienteId': encargo.clienteId,
          'turnoId': turno.id,
        },
        despuesDe: [encargoId, turno.id],
      );
      _revisarQueNoEspere(op);
      return (conNumero, op);
    });
    await _caja.cola.hacer(
      op,
      ruta: () async {
        final encargo = await _api.recibirAnticipo(op);
        anticipo = encargo.anticipos.firstWhere((a) => a.id == op.id);
        _recibido(op);
        _caja.encargos.recordar(usuario, encargo);
      },
      deshacer: (codigo) => codigo != 'numero_repetido' && _liberarNumero(op),
    );
    return _sigue(op) ? null : anticipo;
  }

  /// El Encargo con todo lo que sabe el servidor ahora. Se niega si algo suyo no ha subido: haría otra cuenta.
  Future<Encargo> _alDia(String encargoId) async {
    final usuario = _caja.usuario!;
    if (porConfirmar(encargoId) != null) {
      throw const Rechazo('cambio_por_confirmar');
    }
    await _caja.sincronizar();
    if (_caja.usuario != usuario || _caja.sinConexion) {
      throw const SinConexion();
    }
    final encargo = _caja.encargos.lista
        .where((e) => e.id == encargoId)
        .firstOrNull;
    if (encargo == null) throw const Rechazo('encargo_desconocido');
    _caja.turnos.revisarQueSubio(encargo);
    if (encargo.porSubir != null || _caja.encargos.conAlgoPorSubir(encargoId)) {
      throw const Rechazo('algo_sin_subir');
    }
    return encargo;
  }

  /// Si el Turno no ha subido, esto se quedaría en la cola sin que nadie lo haya pedido todavía al servidor.
  void _revisarQueNoEspere(OperacionPendiente op) {
    final cola = _base.cola(op.usuario.negocioId);
    if (cola.any((otra) => op.despuesDe.contains(otra.id))) {
      throw const Rechazo('algo_sin_subir');
    }
  }

  bool _sigue(OperacionPendiente op) => _todas.any((otra) => otra.id == op.id);

  bool _liberarNumero(OperacionPendiente op) => _caja.turnos.deshacer(
    op.usuario.negocioId,
    op.datos['turnoId'] as String,
    numero: op.datos['numero'] as String,
    sin: (turno) => turno,
  );

  static Map<String, Decimal> _abiertas(Encargo encargo) => {
    for (final l in encargo.lineas)
      if (l.estado.abierta) l.id: l.precio,
  };

  static bool _iguales<K, V>(Map<K, V> uno, Map<K, V> otro) =>
      uno.length == otro.length &&
      uno.entries.every((e) => otro[e.key] == e.value);

  static List<AnticipoDevuelto> _devueltos(OperacionPendiente op) => [
    for (final d in op.datos['devueltos'] as List)
      AnticipoDevuelto.deJson({
        ...d as Map<String, dynamic>,
        'usuario': op.usuario.nombre,
        'devueltoEn': op.datos['canceladoEn'],
      }),
  ];

  /// El servidor ya la guardó: ahora sí sale el dinero del Turno. Repetirla no lo saca dos veces.
  void _cancelada(OperacionPendiente op) {
    final devueltos = _devueltos(op);
    _base.juntos(() {
      final caja = _base.caja(op.usuario.negocioId);
      final turno = caja?.turno;
      if (turno == null || turno.id != op.datos['turnoId']) return;
      _base.guardarCaja(
        op.usuario.negocioId,
        caja!.con(
          turno: turno.con(
            devueltos: [
              ...turno.devueltos,
              for (final d in devueltos)
                if (d.metodo != MetodoDePago.saldoAFavor &&
                    turno.devueltos.every((otro) => otro.id != d.id))
                  d,
            ],
          ),
        ),
      );
    });
    final cancelacion = Cancelacion.deJson({
      ...op.datos,
      'id': op.id,
      'usuario': op.usuario.nombre,
    });
    _caja.encargos.cambiarEnTodos(
      op,
      (e) => e.conCancelacion(cancelacion, devueltos),
    );
    _caja.encargos.moverSaldo(op, [
      for (final d in devueltos)
        if (d.metodo == MetodoDePago.saldoAFavor) -d.monto,
    ]);
  }

  void _recibido(OperacionPendiente op) {
    final anticipo = Anticipo.deJson(Anticipo.deLaCola(op).aJson());
    _caja.encargos.cambiarEnTodos(
      op,
      (e) => e.anticipos.any((a) => a.id == anticipo.id)
          ? e
          : e.conAnticipos([...e.anticipos, anticipo]),
    );
    _caja.encargos.moverSaldo(op, [anticipo.monto]);
  }
}
