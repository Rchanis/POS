import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'api.dart';
import 'base_local.dart';
import 'caja.dart';
import 'encargo.dart';

typedef DatosDeEncargos = (List<Cliente>, List<Encargo>, Decimal?);

/// La parte de la [Caja] que lleva Clientes, Encargos y la cola de lo anotado sin conexión.
class EncargosDeCaja {
  EncargosDeCaja(this._caja, this._api, this._base, this._avisar);

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;

  /// Algo cambió aquí: lo que venga bajando ya es viejo.
  final void Function() _avisar;

  List<Cliente> _clientes = [];
  List<Encargo> _bajados = [];
  List<OperacionPendiente> _cola = [];
  Decimal? _porcentaje;
  Future<void>? _subida;

  /// Los que van ahora mismo por su ruta: la cola no los sube también.
  final Set<String> _porSuRuta = {};

  Usuario get _usuario => _caja.usuario!;

  /// Por nombre.
  List<Cliente> get clientes => _clientes;

  Cliente? cliente(String id) => _clientes.where((c) => c.id == id).firstOrNull;

  /// Lo que se suma al costo para sugerir un precio. Nulo para el Cajero.
  Decimal? get porcentaje => _porcentaje;

  /// Primero los que faltan por subir; después, del más nuevo al más viejo.
  List<Encargo> get lista => [
    for (final op in _cola.reversed)
      if (_bajados.every((e) => e.id != op.id)) _deLaCola(op),
    ..._bajados,
  ];

  /// Los que el servidor no aceptó, aunque la Función ya esté apagada.
  List<Encargo> get rechazados => [
    for (final e in lista)
      if (e.porSubir?.rechazo != null) e,
  ];

  bool get hayPorSubir => _cola.any(_faltaSubir);

  bool _faltaSubir(OperacionPendiente op) =>
      op.rechazo == null && !_porSuRuta.contains(op.id);

  Encargo _deLaCola(OperacionPendiente op) {
    final e = Encargo.deJson({...op.datos, 'id': op.id});
    return Encargo(
      id: e.id,
      clienteId: e.clienteId,
      nota: e.nota,
      anotadoEn: e.anotadoEn,
      lineas: e.lineas,
      porSubir: op,
    ).para(_usuario);
  }

  /// Lo que quedó guardado en el dispositivo para quien entra.
  void abrir() {
    _clientes = _base.clientes(_usuario.negocioId);
    _bajados = _base.encargos(_usuario);
    _porcentaje = _base.porcentaje(_usuario);
    _leerCola();
  }

  void cerrar() {
    _clientes = [];
    _bajados = [];
    _cola = [];
    _porcentaje = null;
  }

  Future<DatosDeEncargos> bajar(Usuario usuario) async {
    final encargos = await _api.encargos(usuario);
    return (
      // Después de los Encargos, para que no falte el Cliente de ninguno.
      await _api.clientes(usuario),
      encargos,
      usuario.esDueno ? await _api.porcentajeSugerido(usuario) : null,
    );
  }

  void poner(DatosDeEncargos datos) {
    _base.guardarClientes(_usuario.negocioId, datos.$1);
    _base.guardarEncargos(_usuario, datos.$2);
    if (datos.$3 case final porcentaje?) {
      _base.guardarPorcentaje(_usuario, porcentaje);
    }
    abrir();
  }

  /// Sube la cola en orden, una sola vez a la vez. Lanza [SinConexion] si no llega.
  Future<void> subir() =>
      _subida ??= _subir(_usuario.negocioId).whenComplete(() {
        _subida = null;
      });

  Future<void> _subir(String negocioId) async {
    while (true) {
      final op = _base.cola(negocioId).where(_faltaSubir).firstOrNull;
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
      }
      if (rechazo != null) {
        _base.rechazar(op.id, rechazo);
      } else {
        // Primero se guarda como subido: así no desaparece si la app se cierra aquí.
        final encargo = Encargo.deJson({...op.datos, 'id': op.id});
        for (final u in {op.usuario, ?_caja.usuario}) {
          if (u.negocioId == negocioId) _recordar(u, encargo.para(u));
        }
        _base.quitar(op.id);
      }
      _leerCola();
      _avisar();
    }
  }

  /// Primero se guarda en el dispositivo, para no perderlo si la app se cierra. Con conexión va por
  /// su ruta, que puede lanzar [Rechazo]; sin ella queda en la cola.
  Future<void> anotar(Encargo encargo, Map<String, Uint8List> fotos) async {
    final usuario = _usuario;
    _base.encolar(
      OperacionPendiente(
        id: encargo.id,
        usuario: usuario,
        tipo: 'encargo',
        datos: encargo.datos(),
        fotos: [...fotos.keys],
      ),
      fotos,
    );
    if (!_caja.sinConexion) {
      _porSuRuta.add(encargo.id);
      try {
        for (final MapEntry(key: id, value: foto) in fotos.entries) {
          await _api.subirFoto(usuario, id, foto);
        }
        _recordar(usuario, await _api.anotarEncargo(usuario, encargo));
        _base.quitar(encargo.id);
        return;
      } on SinConexion {
        // Quizá sí llegó y se perdió la respuesta: sigue en la cola con el mismo id.
      } on Rechazo catch (r) {
        // Si quien lo anotó ya salió no lo vería en su pantalla: queda a la vista en la cola.
        _caja.usuario == usuario
            ? _base.quitar(encargo.id)
            : _base.rechazar(encargo.id, r.codigo);
        rethrow;
      } finally {
        _porSuRuta.remove(encargo.id);
        _leerCola();
        _avisar();
      }
    }
    _leerCola();
    _avisar();
    _caja.sincronizar().ignore();
  }

  /// Vuelve a subir uno que el servidor no aceptó.
  Future<void> reintentar(String id) {
    _base.rechazar(id, null);
    _leerCola();
    _avisar();
    return _caja.sincronizar();
  }

  /// Borra del dispositivo uno que el servidor no aceptó.
  void descartar(String id) {
    _base.quitar(id);
    _leerCola();
    _avisar();
  }

  /// Pide conexión. Si el teléfono ya es de otro Cliente y no se dice [aunqueSeRepita],
  /// devuelve ese otro (con otro id) y no registra nada.
  Future<Cliente> registrarCliente(
    Cliente nuevo, {
    bool aunqueSeRepita = false,
  }) async {
    final usuario = _usuario;
    final cliente = await _api.registrarCliente(usuario, nuevo, aunqueSeRepita);
    final todos = [
      for (final c in _base.clientes(usuario.negocioId))
        if (c.id != cliente.id) c,
      cliente,
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));
    _base.guardarClientes(usuario.negocioId, todos);
    if (_caja.usuario?.negocioId == usuario.negocioId) _clientes = todos;
    _avisar();
    return cliente;
  }

  /// Solo el Dueño. Pide conexión.
  Future<void> cambiarPrecio(
    String encargoId,
    String lineaId,
    Decimal precio,
  ) async {
    final usuario = _usuario;
    _recordar(
      usuario,
      await _api.cambiarPrecio(usuario, encargoId, lineaId, precio),
    );
    _avisar();
  }

  /// Aparta una cosa que ya llegó. Pide conexión.
  Future<void> marcarLlego(String encargoId, String lineaId) async {
    final usuario = _usuario;
    _recordar(usuario, await _api.marcarLlego(usuario, encargoId, lineaId));
    _avisar();
  }

  /// Solo el Dueño. Pide conexión.
  Future<void> cambiarPorcentaje(Decimal porcentaje) async {
    final usuario = _usuario;
    await _api.cambiarPorcentaje(usuario, porcentaje);
    _base.guardarPorcentaje(usuario, porcentaje);
    if (_caja.usuario == usuario) _porcentaje = porcentaje;
    _avisar();
  }

  Future<Uint8List> foto(String id) async =>
      _base.fotoPorSubir(id) ?? await _api.foto(_usuario, id);

  /// Guarda uno solo en lo bajado, en su lugar o de primero.
  void _recordar(Usuario usuario, Encargo encargo) {
    final guardados = _base.encargos(usuario);
    final donde = guardados.indexWhere((e) => e.id == encargo.id);
    donde < 0 ? guardados.insert(0, encargo) : guardados[donde] = encargo;
    _base.guardarEncargos(usuario, guardados);
    if (_caja.usuario == usuario) _bajados = guardados;
  }

  void _leerCola() {
    final usuario = _caja.usuario;
    _cola = usuario == null ? [] : _base.cola(usuario.negocioId);
  }
}
