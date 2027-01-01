import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'caja.dart';
import 'encargo.dart';
import 'id.dart';
import 'venta.dart';

/// Qué pasa al fiar un monto: cabe en el Límite, lo pasa y solo se avisa, o no se puede.
enum AvisoDeFiado { ninguno, avisa, bloqueado }

/// La parte de la [Caja] que entrega y cobra Encargos, devuelve lo que sobra y fía.
/// El número, el Turno y la cola van en una sola transacción de `caja.turnos`.
class EntregasDeCaja {
  EntregasDeCaja(this._caja, this._api, this._avisar) {
    _caja.cola.alSubir['venta'] = _caja.encargos.recordarVenta;
    _caja.cola.alSubir['devolucion_de_anticipo'] =
        _caja.encargos.recordarDevolucion;
  }

  final Caja _caja;
  final Api _api;
  final void Function() _avisar;

  /// Con conexión puede lanzar [Rechazo] y no queda nada; sin ella queda en la cola.
  ///
  /// [pagos] es el resto, sin el Anticipo, y debe sumar lo que hay que cobrar; [fotos], las de sus Comprobantes. Si
  /// con esto sobra Anticipo, [devolver] dice cómo se regresa; con nulo queda a la vista para devolverlo después.
  Future<Venta> entregar(
    String encargoId, {
    required Set<String> lineas,
    required List<Pago> pagos,
    Map<String, Uint8List> fotos = const {},
    MetodoDePago? devolver,
  }) async {
    final usuario = _caja.usuario!;
    final encargo = _elEncargo(encargoId);
    _revisarLineas(encargo, lineas);
    final cuenta = encargo.cuentaDe(lineas);
    _revisarPagos(pagos, cuenta.aCobrar);
    fotos.values.forEach(revisarFoto);

    final cliente = _caja.encargos.cliente(encargo.clienteId);
    final fiado = pagos
        .where((p) => p.forma == FormaDePago.fiado)
        .map((p) => p.monto)
        .firstOrNull;
    if (fiado != null) {
      if (cliente == null || !cliente.puedeFiar) {
        throw const Rechazo('no_puede_fiar');
      }
      if (revisarFiado(cliente, fiado) == AvisoDeFiado.bloqueado) {
        throw const Rechazo('sobre_el_limite');
      }
    }

    final porLaCola = _hayPorSubir(encargoId);
    late Venta venta;
    late String turnoId;
    final op = _caja.turnos.guardar((caja) {
      final turno = _caja.turnos.abiertoEn(caja);
      if (turno == null) throw const Rechazo('sin_turno');
      final devuelto = devolver == null || cuenta.sobra == Decimal.zero
          ? null
          : _devuelto(turno, cuenta.sobra, devolver, usuario);
      final conNumero = caja.con(ultimoNumero: caja.ultimoNumero + 1);
      turnoId = turno.id;
      venta = Venta(
        id: nuevoId(),
        numero: conNumero.numero,
        usuario: usuario.nombre,
        vendidaEn: DateTime.now(),
        lineas: [
          for (final l in encargo.lineas)
            if (lineas.contains(l.id))
              LineaVendida(
                id: l.id,
                descripcion: l.descripcion,
                cantidad: l.cantidad,
                precio: l.precio,
              ),
        ],
        pagos: [
          if (cuenta.anticipo > Decimal.zero)
            Pago(forma: FormaDePago.anticipo, monto: cuenta.anticipo),
          ...pagos,
        ],
        anticipoUsado: cuenta.anticipo,
        saldoNuevo: fiado == null ? null : cliente!.saldo + fiado,
      );
      return (
        conNumero.con(
          turno: turno.con(
            ventas: [...turno.ventas, venta],
            devueltos: [...turno.devueltos, ?devuelto],
          ),
        ),
        _caja.turnos.operacion(
          venta.id,
          'venta',
          {
            ...venta.aJson()
              ..remove('id')
              ..remove('usuario'),
            'encargoId': encargoId,
            'clienteId': encargo.clienteId,
            'turnoId': turno.id,
            'devuelto': devuelto == null
                ? null
                : (devuelto.aJson()
                    ..remove('usuario')
                    ..remove('devueltoEn')),
          },
          despuesDe: [encargoId, turno.id],
          fotos: [...fotos.keys],
        ),
      );
    }, fotos);
    await _caja.cola.hacer(
      op,
      fotos: fotos,
      // Con algo de este Encargo sin subir, el servidor haría otra cuenta: esta sube detrás, como algo ya hecho.
      ruta: porLaCola
          ? null
          : () async {
              final (encargo, cliente) = await _api.entregar(op);
              venta = encargo.ventas.firstWhere((v) => v.id == op.id);
              _caja.encargos.recordar(usuario, encargo);
              _caja.encargos.recordarVenta(op);
              _caja.encargos.recordarCliente(usuario.negocioId, cliente);
            },
      // Con un número repetido no: se volvería a dar el mismo. Queda a la vista entre lo que no subió.
      deshacer: (codigo) =>
          codigo != 'numero_repetido' &&
          _caja.turnos.deshacer(
            op.usuario.negocioId,
            turnoId,
            numero: venta.numero,
            sin: (turno) => turno.con(
              ventas: [
                for (final v in turno.ventas)
                  if (v.id != op.id) v,
              ],
              devueltos: [
                for (final d in turno.devueltos)
                  if (d.id != AnticipoDevuelto.deLaCola(op)?.id) d,
              ],
            ),
          ),
    );
    return venta;
  }

  /// Regresa al Cliente todo lo que sobra de un Encargo. Con conexión puede lanzar [Rechazo]; sin ella, a la cola.
  Future<void> devolver(String encargoId, MetodoDePago metodo) async {
    final usuario = _caja.usuario!;
    final sobra = _elEncargo(encargoId).sobra;
    if (sobra == Decimal.zero) throw const Rechazo('devolucion_de_mas');
    final porLaCola = _hayPorSubir(encargoId);
    late String turnoId;
    final op = _caja.turnos.guardar((caja) {
      final turno = _caja.turnos.abiertoEn(caja);
      if (turno == null) throw const Rechazo('sin_turno');
      turnoId = turno.id;
      final devuelto = _devuelto(turno, sobra, metodo, usuario);
      return (
        caja.con(turno: turno.con(devueltos: [...turno.devueltos, devuelto])),
        _caja.turnos.operacion(
          devuelto.id,
          'devolucion_de_anticipo',
          {
            ...devuelto.aJson()
              ..remove('id')
              ..remove('usuario'),
            'encargoId': encargoId,
            'turnoId': turno.id,
          },
          despuesDe: [encargoId, turno.id],
        ),
      );
    });
    await _caja.cola.hacer(
      op,
      ruta: porLaCola
          ? null
          : () async {
              _caja.encargos.recordar(usuario, await _api.devolverAnticipo(op));
              _caja.encargos.recordarDevolucion(op);
            },
      deshacer: (_) => _caja.turnos.deshacer(
        op.usuario.negocioId,
        turnoId,
        sin: (turno) => turno.con(
          devueltos: [
            for (final d in turno.devueltos)
              if (d.id != op.id) d,
          ],
        ),
      ),
    );
  }

  /// Contra el Saldo que conoce la Caja. Sin conexión el Límite solo avisa.
  AvisoDeFiado revisarFiado(Cliente cliente, Decimal monto) {
    final limite = cliente.limite;
    if (limite == null || cliente.saldo + monto <= limite) {
      return AvisoDeFiado.ninguno;
    }
    return _caja.configuracion!.limiteBloquea && !_caja.sinConexion
        ? AvisoDeFiado.bloqueado
        : AvisoDeFiado.avisa;
  }

  /// Los Clientes que deben más de su Límite: se avisó y se siguió, o pasó sin conexión.
  List<Cliente> get sobreSuLimite => [
    for (final c in _caja.encargos.clientes)
      if (c.limite case final limite? when c.saldo > limite) c,
  ];

  /// Solo el Dueño. Pide conexión.
  Future<void> cambiarFiado(
    String clienteId, {
    required bool puedeFiar,
    Decimal? limite,
  }) async {
    final usuario = _caja.usuario!;
    final cliente = await _api.cambiarFiado(
      usuario,
      clienteId,
      puedeFiar: puedeFiar,
      limite: limite,
    );
    _caja.encargos.recordarCliente(usuario.negocioId, cliente);
    _avisar();
  }

  Encargo _elEncargo(String id) {
    final encargo = _caja.encargos.lista.firstWhere((e) => e.id == id);
    _caja.turnos.revisarQueSubio(encargo);
    return encargo;
  }

  void _revisarLineas(Encargo encargo, Set<String> lineas) {
    final suyas = encargo.lineas.where((l) => lineas.contains(l.id)).toList();
    if (lineas.isEmpty || suyas.length != lineas.length) {
      throw const Rechazo('datos_invalidos');
    }
    if (suyas.any((l) => !l.estado.abierta)) {
      throw const Rechazo('linea_cerrada');
    }
    if (suyas.any((l) => l.estado != EstadoDeLinea.tienda)) {
      throw const Rechazo('no_ha_llegado');
    }
  }

  void _revisarPagos(List<Pago> pagos, Decimal aCobrar) {
    final formas = {for (final p in pagos) p.forma};
    final bien =
        formas.length == pagos.length &&
        !formas.contains(FormaDePago.anticipo) &&
        pagos.every((p) {
          final recibido = p.recibido;
          return p.monto > Decimal.zero &&
              p.monto.round(scale: 2) == p.monto &&
              (recibido == null ||
                  p.forma == FormaDePago.efectivo &&
                      recibido >= p.monto &&
                      recibido.round(scale: 2) == recibido);
        });
    if (!bien) throw const Rechazo('datos_invalidos');
    if (pagos.fold(Decimal.zero, (s, p) => s + p.monto) != aCobrar) {
      throw const Rechazo('pago_no_cuadra');
    }
    final conComprobante = _caja.configuracion!.conComprobante;
    if (pagos.any(
      (p) =>
          conComprobante.contains(p.forma.metodo) &&
          p.referencia == null &&
          p.fotoId == null,
    )) {
      throw const Rechazo('falta_comprobante');
    }
  }

  AnticipoDevuelto _devuelto(
    Turno turno,
    Decimal monto,
    MetodoDePago metodo,
    Usuario usuario,
  ) {
    if (metodo == MetodoDePago.efectivo && turno.esperado < monto) {
      throw const Rechazo('sin_efectivo');
    }
    return AnticipoDevuelto(
      id: nuevoId(),
      monto: monto,
      metodo: metodo,
      usuario: usuario.nombre,
      devueltoEn: DateTime.now(),
    );
  }

  bool _hayPorSubir(String encargoId) => [
    for (final tipo in const ['anticipo', 'venta', 'devolucion_de_anticipo'])
      ..._caja.cola.de(tipo),
  ].any((op) => op.datos['encargoId'] == encargoId);
}
