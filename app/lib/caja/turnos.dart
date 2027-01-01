import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'base_local.dart';
import 'caja.dart';
import 'cola.dart';
import 'dinero_del_viaje.dart';
import 'encargo.dart';
import 'id.dart';

/// La parte de la [Caja] que lleva su serie, su Turno, los Anticipos y el Corte. Registrarla pide conexión;
/// lo demás no. EntregasDeCaja usa su [guardar] y su [deshacer] para lo que entrega y devuelve en el Turno.
class TurnosDeCaja {
  TurnosDeCaja(this._caja, this._api, this._base, this._avisar);

  static const _tipos = [
    'turno',
    'anticipo',
    'venta',
    'devolucion_de_anticipo',
    DineroDeCaja.tipoSalida,
    'corte',
  ];
  static final _maximo = Decimal.fromInt(1000000000);

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;
  final void Function() _avisar;

  String get _negocio => _caja.usuario!.negocioId;

  /// Nulo: este dispositivo no es una Caja de este Negocio.
  CajaRegistrada? get registrada => _base.caja(_negocio);

  /// Nulo: no hay Turno abierto.
  Turno? get abierto => abiertoEn(registrada);

  /// El de una copia recién leída, para cambiarla dentro de [guardar].
  Turno? abiertoEn(CajaRegistrada? caja) =>
      caja?.turno?.corte == null ? caja?.turno : null;

  /// Lo que no subió. No se descarta: es dinero que sí se recibió o se contó, y quizá ya llegó.
  List<OperacionPendiente> get fallidas => [
    for (final tipo in _tipos)
      for (final op in _caja.cola.de(tipo))
        if (op.rechazo != null) op,
  ];

  /// Solo el Dueño. Pide conexión.
  Future<void> registrar() async {
    final usuario = _caja.usuario!;
    final nueva = await _api.registrarCaja(usuario, _base.dispositivo());
    _base.juntos(() {
      if (_base.caja(usuario.negocioId) == null) {
        _base.guardarCaja(usuario.negocioId, nueva);
      }
    });
    _avisar();
  }

  Future<void> abrir(Decimal fondoInicial) async {
    _revisar(fondoInicial >= Decimal.zero && _enCentavos(fondoInicial));
    await _caja.cola.hacer(
      guardar((caja) {
        if (abiertoEn(caja) != null) throw const Rechazo('turno_abierto');
        final turno = Turno(
          id: nuevoId(),
          usuario: _caja.usuario!.nombre,
          abiertoEn: DateTime.now(),
          fondoInicial: fondoInicial,
        );
        return (
          caja.con(turno: turno),
          operacion(
            turno.id,
            'turno',
            {
              'cajaId': caja.id,
              'abiertoEn': turno.aJson()['abiertoEn'],
              'fondoInicial': '$fondoInicial',
            },
            // El servidor no abre uno mientras no le llegue el Corte del anterior.
            despuesDe: [?caja.turno?.corte?.id],
          ),
        );
      }),
    );
  }

  /// Con conexión puede lanzar [Rechazo] y no queda nada; sin ella queda en la cola.
  Future<Anticipo> recibir(
    String encargoId, {
    required Decimal monto,
    required MetodoDePago metodo,
    String? referencia,
    Uint8List? foto,
  }) async {
    final usuario = _caja.usuario!;
    final encargo = _caja.encargos.lista.firstWhere((e) => e.id == encargoId);
    revisarQueSubio(encargo);
    _revisar(monto > Decimal.zero && _enCentavos(monto));
    if (monto > encargo.falta) throw const Rechazo('anticipo_de_mas');
    if (referencia == null &&
        foto == null &&
        _caja.configuracion!.conComprobante.contains(metodo)) {
      throw const Rechazo('falta_comprobante');
    }
    if (foto != null) revisarFoto(foto);

    final porLaCola = _caja.encargos.conAlgoPorSubir(encargoId);
    final fotos = {nuevoId(): ?foto};
    late Anticipo anticipo;
    final op = guardar((caja) {
      final turno = abiertoEn(caja);
      if (turno == null) throw const Rechazo('sin_turno');
      final conNumero = caja.con(ultimoNumero: caja.ultimoNumero + 1);
      anticipo = Anticipo(
        id: nuevoId(),
        numero: conNumero.numero,
        monto: monto,
        metodo: metodo,
        referencia: referencia,
        fotoId: fotos.keys.firstOrNull,
        usuario: usuario.nombre,
        recibidoEn: DateTime.now(),
        total: encargo.totalPorEntregar,
        dejado: encargo.dejado + monto,
      );
      return (
        conNumero.con(
          turno: turno.con(anticipos: [...turno.anticipos, anticipo]),
        ),
        operacion(
          anticipo.id,
          'anticipo',
          {
            ...anticipo.aJson()
              ..remove('id')
              ..remove('usuario'),
            'encargoId': encargoId,
            'turnoId': turno.id,
          },
          despuesDe: [encargoId, turno.id],
          fotos: [...fotos.keys],
        ),
      );
    }, fotos);
    await _caja.cola.hacer(
      op,
      fotos: fotos,
      // Con algo de este Encargo sin subir, el servidor haría otra cuenta: este sube detrás.
      ruta: porLaCola
          ? null
          : () async {
              final encargo = await _api.recibirAnticipo(op);
              // El servidor sabe de lo que otra Caja recibió: el documento lleva su total y lo dejado.
              anticipo = encargo.anticipos.firstWhere((a) => a.id == op.id);
              _caja.encargos.recordar(usuario, encargo);
              _caja.encargos.recordarAnticipo(op);
            },
      // Con un número repetido no: se volvería a dar el mismo. Queda a la vista entre lo que no subió.
      deshacer: (codigo) =>
          codigo != 'numero_repetido' &&
          deshacer(
            op.usuario.negocioId,
            op.datos['turnoId'] as String,
            numero: anticipo.numero,
            sin: (turno) => turno.con(
              anticipos: [
                for (final a in turno.anticipos)
                  if (a.id != op.id) a,
              ],
            ),
          ),
    );
    return anticipo;
  }

  /// Quita del Turno algo que el servidor no aceptó, como queda con [sin], y libera su [numero] si llevaba uno. Falso si
  /// ya no se puede sin dejar un hueco en la serie o cambiar un Corte.
  bool deshacer(
    String negocioId,
    String turnoId, {
    required Turno Function(Turno turno) sin,
    String? numero,
  }) {
    final caja = _base.caja(negocioId)!;
    final turno = abiertoEn(caja);
    if (turno?.id != turnoId || (numero != null && caja.numero != numero)) {
      return false;
    }
    _base.guardarCaja(
      negocioId,
      caja.con(
        ultimoNumero: caja.ultimoNumero - (numero == null ? 0 : 1),
        turno: sin(turno!),
      ),
    );
    return true;
  }

  /// Saca efectivo de la gaveta para el Viaje que se ve. Solo el Dueño, también sin conexión. No se compara con lo
  /// que debería haber, que no se dice antes de contar.
  Future<void> sacarParaElViaje(Decimal monto) async {
    if (!_caja.usuario!.esDueno) throw const Rechazo('solo_dueno');
    DineroDeCaja.revisarMonto(monto);
    await _caja.cola.hacer(
      guardar((caja) {
        final turno = abiertoEn(caja);
        if (turno == null) throw const Rechazo('sin_turno');
        final viaje = _caja.compras.datos;
        // Todavía no baja: se iría al primer Viaje sin saber si es el de ahora.
        if (viaje == null) throw const SinConexion();
        final salida = Salida(id: nuevoId(), monto: monto, en: DateTime.now());
        return (
          caja.con(turno: turno.con(salidas: [...turno.salidas, salida])),
          operacion(
            salida.id,
            DineroDeCaja.tipoSalida,
            {
              ...salida.aJson()..remove('id'),
              'turnoId': turno.id,
              'viajeId': viaje.viajeId,
            },
            despuesDe: [turno.id],
          ),
        );
      }),
    );
  }

  Future<CorteDeCaja> cortar(Decimal contado) async {
    _revisar(contado >= Decimal.zero && _enCentavos(contado));
    late CorteDeCaja corte;
    await _caja.cola.hacer(
      guardar((caja) {
        final turno = abiertoEn(caja);
        if (turno == null) throw const Rechazo('sin_turno');
        if (_caja.cancelaciones.esperaDineroDe(turno.id)) {
          throw const Rechazo('corte_por_confirmar');
        }
        corte = CorteDeCaja(
          id: nuevoId(),
          usuario: _caja.usuario!.nombre,
          cortadoEn: DateTime.now(),
          esperado: turno.esperado,
          contado: contado,
        );
        return (
          caja.con(turno: turno.con(corte: corte)),
          operacion(
            corte.id,
            'corte',
            {
              ...corte.aJson()
                ..remove('id')
                ..remove('usuario'),
              'turnoId': turno.id,
            },
            despuesDe: [turno.id],
          ),
        );
      }),
    );
    return corte;
  }

  /// No se mueve dinero de un Encargo que el servidor no quiso, ni de uno que quizá ya se canceló. Lanza [Rechazo].
  void revisarQueSubio(Encargo encargo) {
    if (_caja.cancelaciones.porConfirmar(encargo.id) != null) {
      throw const Rechazo('cambio_por_confirmar');
    }
    if (encargo.porSubir?.rechazo case final rechazo?
        when rechazo != fallaDelServidor) {
      throw const Rechazo('encargo_no_subio');
    }
  }

  /// Lee la Caja, la cambia y encola la operación, todo o nada: un cierre a medias no salta ni repite un número.
  OperacionPendiente guardar(
    (CajaRegistrada, OperacionPendiente) Function(CajaRegistrada caja) cambio, [
    Map<String, Uint8List> fotos = const {},
  ]) => _base.juntos(() {
    final antes = registrada;
    if (antes == null) throw const Rechazo('sin_caja');
    final (despues, op) = cambio(antes);
    _base.guardarCaja(_negocio, despues);
    _base.encolar(op, fotos);
    return op;
  });

  OperacionPendiente operacion(
    String id,
    String tipo,
    Map<String, dynamic> datos, {
    required List<String> despuesDe,
    List<String> fotos = const [],
  }) => OperacionPendiente(
    id: id,
    usuario: _caja.usuario!,
    tipo: tipo,
    datos: {...datos, 'despuesDe': despuesDe},
    fotos: fotos,
  );

  static bool _enCentavos(Decimal monto) =>
      monto < _maximo && monto.round(scale: 2) == monto;

  static void _revisar(bool bien) {
    if (!bien) throw const Rechazo('datos_invalidos');
  }
}
