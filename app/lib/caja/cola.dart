import 'dart:typed_data';

import 'api.dart';
import 'base_local.dart';
import 'caja.dart';

/// El motivo de lo que hizo fallar al servidor: a diferencia de un rechazo, se reintenta solo.
const fallaDelServidor = 'falla_del_servidor';

/// Algo hecho en la Caja que falta por subir. Sube a nombre de quien lo hizo.
class OperacionPendiente {
  const OperacionPendiente({
    required this.id,
    required this.usuario,
    required this.tipo,
    required this.datos,
    this.fotos = const [],
    this.rechazo,
  });

  /// También es el id de lo que crea.
  final String id;
  final Usuario usuario;
  final String tipo;
  final Map<String, dynamic> datos;

  /// Las que deben subir antes.
  final List<String> fotos;

  /// Por qué no subió. Solo se vuelve a intentar sola si es [fallaDelServidor].
  final String? rechazo;

  /// Las que deben haber subido antes: mientras una siga en la cola, esta espera.
  List<String> get despuesDe =>
      (datos['despuesDe'] as List? ?? const []).cast<String>();
}

/// Lo hecho en la Caja que falta por subir, de cualquier tipo, en orden.
/// Cada tipo muestra lo suyo con [de], también lo rechazado, y dice en [alSubir] qué hacer al terminar.
class ColaDeCaja {
  ColaDeCaja(this._caja, this._api, this._base, this._avisar);

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;

  /// Algo cambió aquí: lo que venga bajando ya es viejo.
  final void Function() _avisar;

  /// Por tipo: qué recordar de una operación aceptada, antes de quitarla de la cola.
  final Map<String, void Function(OperacionPendiente op)> alSubir = {};

  List<OperacionPendiente> _pendientes = [];
  Future<void>? _subida;

  /// Las que van ahora mismo por su ruta: la cola no las sube también.
  final Set<String> _porSuRuta = {};

  /// Las de ese tipo, de la más vieja a la más nueva.
  List<OperacionPendiente> de(String tipo) => [
    for (final op in _pendientes)
      if (op.tipo == tipo) op,
  ];

  bool get hayPorSubir => _pendientes.any(_faltaSubir);

  /// Otra de la cola la necesita antes: no se puede descartar.
  bool laEsperan(String id) =>
      _pendientes.any((op) => op.despuesDe.contains(id));

  bool _faltaSubir(OperacionPendiente op) =>
      (op.rechazo == null || op.rechazo == fallaDelServidor) &&
      !_porSuRuta.contains(op.id);

  /// Lee lo pendiente del Negocio de quien está en la Caja.
  void leer() {
    final usuario = _caja.usuario;
    _pendientes = usuario == null ? [] : _base.cola(usuario.negocioId);
  }

  /// Sube en orden, una sola vez a la vez. Lanza [SinConexion] si no llega al servidor.
  Future<void> subir() =>
      _subida ??= _subir(_caja.usuario!.negocioId).whenComplete(() {
        _subida = null;
      });

  Future<void> _subir(String negocioId) async {
    final fallidas = <String>{};
    while (true) {
      final cola = _base.cola(negocioId);
      final op = cola
          .where(
            (op) =>
                _faltaSubir(op) &&
                !fallidas.contains(op.id) &&
                !_espera(op, cola),
          )
          .firstOrNull;
      if (op == null) return;
      String? rechazo;
      try {
        for (final id in op.fotos) {
          final foto = _base.fotoPorSubir(id);
          if (foto != null) await _api.subirFoto(op.usuario, id, foto);
        }
        rechazo = await _api.subirOperacion(op);
      } on Rechazo catch (r) {
        rechazo = r.codigo;
      } on FallaDelServidor {
        fallidas.add(op.id);
        rechazo = fallaDelServidor;
      }
      if (rechazo != null) {
        _base.rechazar(op.id, rechazo);
      } else {
        // Primero se guarda como subida: así no desaparece si la app se cierra aquí.
        alSubir[op.tipo]?.call(op);
        _base.quitar(op.id);
      }
      _cambio();
    }
  }

  bool _espera(OperacionPendiente op, List<OperacionPendiente> cola) =>
      cola.any((otra) => op.despuesDe.contains(otra.id));

  /// Primero se guarda en el dispositivo, para no perderla si la app se cierra. Con conexión sube sus
  /// [fotos] y va por su [ruta], que puede lanzar [Rechazo]; sin ella, o si espera a otra, queda en la cola.
  ///
  /// [deshacer] es para lo que ya cambió algo en la Caja (un número, el Turno): con el código del rechazo, lo regresa
  /// junto con sacarla de la cola. Si no se puede, o quien la hizo ya salió, no lanza: sigue en la cola y sube como
  /// algo ya hecho.
  Future<void> hacer(
    OperacionPendiente op, {
    Map<String, Uint8List> fotos = const {},
    Future<void> Function()? ruta,
    bool Function(String codigo)? deshacer,
  }) async {
    final entrada = _caja.entrada;
    _base.encolar(op, fotos);
    if (ruta != null &&
        !_caja.sinConexion &&
        !_espera(op, _base.cola(op.usuario.negocioId))) {
      _porSuRuta.add(op.id);
      try {
        for (final MapEntry(key: id, value: foto) in fotos.entries) {
          await _api.subirFoto(op.usuario, id, foto);
        }
        await ruta();
        _base.quitar(op.id);
        return;
      } on SinConexion {
        // Quizá sí llegó y se perdió la respuesta: sigue en la cola con el mismo id.
      } on Rechazo catch (r) {
        // Si quien la hizo ya salió no lo vería en su pantalla: queda a la vista en la cola.
        final seQuita =
            _caja.usuario == op.usuario &&
            _caja.entrada == entrada &&
            !laEsperan(op.id);
        if (deshacer == null) {
          seQuita ? _base.quitar(op.id) : _base.rechazar(op.id, r.codigo);
          rethrow;
        }
        final deshecha = _base.juntos(() {
          // Si ya no está, otra ventana de la app la subió.
          final sigue = _base
              .cola(op.usuario.negocioId)
              .any((otra) => otra.id == op.id);
          if (!seQuita || !sigue || !deshacer(r.codigo)) return false;
          _base.quitar(op.id);
          return true;
        });
        if (deshecha) rethrow;
      } finally {
        _porSuRuta.remove(op.id);
        _cambio();
      }
    }
    _cambio();
    _caja.sincronizar().ignore();
  }

  /// Vuelve a subir una que no subió.
  Future<void> reintentar(String id) {
    _base.rechazar(id, null);
    _cambio();
    return _caja.sincronizar();
  }

  /// Borra del dispositivo una que no subió, si ninguna otra la espera.
  void descartar(String id) {
    if (laEsperan(id)) return;
    _base.quitar(id);
    _cambio();
  }

  void _cambio() {
    leer();
    _avisar();
  }
}
