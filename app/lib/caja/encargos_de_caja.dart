import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'base_local.dart';
import 'caja.dart';
import 'cola.dart';
import 'encargo.dart';
import 'revision_de_precios.dart';

typedef DatosDeEncargos = (List<Cliente>, List<Encargo>, Decimal?);

/// La parte de la [Caja] que lleva Clientes y Encargos.
class EncargosDeCaja {
  EncargosDeCaja(this._caja, this._api, this._base, this._avisar) {
    _caja.cola.alSubir[_tipo] = _subido;
    _caja.cola.alSubir['anticipo'] = recordarAnticipo;
  }

  static const _tipo = 'encargo';

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;

  /// Algo cambió aquí: lo que venga bajando ya es viejo.
  final void Function() _avisar;

  List<Cliente> _clientes = [];
  List<Encargo> _bajados = [];
  Decimal? _porcentaje;

  Usuario get _usuario => _caja.usuario!;

  /// Por nombre.
  List<Cliente> get clientes => _clientes;

  Cliente? cliente(String id) => _clientes.where((c) => c.id == id).firstOrNull;

  /// Lo que se suma al costo para sugerir un precio. Nulo para el Cajero.
  Decimal? get porcentaje => _porcentaje;

  /// Primero los que faltan por subir; después, del más nuevo al más viejo.
  /// Con lo que se acaba de marcar en la Lista de compras y los Anticipos que faltan por subir.
  List<Encargo> get lista {
    final pendientes = _caja.cola.de('anticipo');
    return [
      for (final e in _caja.compras.conLoMarcado([
        for (final op in _caja.cola.de(_tipo).reversed)
          if (_bajados.every((e) => e.id != op.id)) _deLaCola(op),
        for (final e in _bajados) _comoSeVe(e),
      ]))
        pendientes.any((op) => op.datos['encargoId'] == e.id)
            ? e.conAnticipos([
                ...e.anticipos,
                for (final op in pendientes)
                  if (op.datos['encargoId'] == e.id &&
                      e.anticipos.every((a) => a.id != op.id))
                    Anticipo.deLaCola(op),
              ])
            : e,
    ];
  }

  /// El dinero de Clientes que tiene el Negocio y todavía no es Venta, hasta donde sabe este dispositivo.
  Decimal get anticiposPorEntregar =>
      lista.fold(Decimal.zero, (suma, e) => suma + e.dejado);

  /// De eso, lo que se dejó de más.
  Decimal get anticiposDeMas =>
      lista.fold(Decimal.zero, (suma, e) => suma + e.sobra);

  Encargo _comoSeVe(Encargo encargo) =>
      encargo.para(_usuario, conCodigos: _caja.codigos.seVen);

  /// Los que no subieron, aunque la Función ya esté apagada.
  List<Encargo> get rechazados => [
    for (final e in lista)
      if (e.porSubir?.rechazo != null) e,
  ];

  Encargo _deLaCola(OperacionPendiente op) {
    final e = Encargo.deJson({...op.datos, 'id': op.id});
    return _comoSeVe(
      Encargo(
        id: e.id,
        clienteId: e.clienteId,
        nota: e.nota,
        anotadoEn: e.anotadoEn,
        lineas: e.lineas,
        porSubir: op,
      ),
    );
  }

  /// Lo que quedó guardado en el dispositivo para quien entra.
  void abrir() {
    _clientes = _base.clientes(_usuario.negocioId);
    _bajados = _base.encargos(_usuario);
    _porcentaje = _base.porcentaje(_usuario);
  }

  void cerrar() {
    _clientes = [];
    _bajados = [];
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

  void _subido(OperacionPendiente op) {
    final encargo = Encargo.deJson({...op.datos, 'id': op.id});
    for (final u in {op.usuario, ?_caja.usuario}) {
      if (u.negocioId == op.usuario.negocioId) recordar(u, encargo.para(u));
    }
  }

  /// Con conexión puede lanzar [Rechazo]; sin ella queda en la cola.
  Future<void> anotar(Encargo encargo, Map<String, Uint8List> fotos) {
    final usuario = _usuario;
    return _caja.cola.hacer(
      OperacionPendiente(
        id: encargo.id,
        usuario: usuario,
        tipo: _tipo,
        datos: encargo.datos(),
        fotos: [...fotos.keys],
      ),
      fotos: fotos,
      ruta: () async =>
          recordar(usuario, await _api.anotarEncargo(usuario, encargo)),
    );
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

  /// Solo el Dueño. Pide conexión. Se rechaza si el precio ya no es el de [vista], la línea como se
  /// veía al decidir.
  Future<void> cambiarPrecio(
    String encargoId,
    LineaDeEncargo vista,
    Decimal precio,
  ) async {
    final usuario = _usuario;
    recordar(
      usuario,
      await _api.cambiarPrecio(
        usuario,
        encargoId,
        vista.id,
        precio,
        vista.precio,
      ),
    );
    _guardarPropuesto(usuario, vista.id, null);
    _avisar();
  }

  /// El código de algo que no es Producto. Nulo lo quita. Solo el Dueño. Pide conexión.
  Future<void> ponerCodigo(
    String encargoId,
    String lineaId,
    String proveedorId,
    String? codigo,
  ) async {
    final usuario = _usuario;
    recordar(
      usuario,
      await _api.ponerCodigoDeLinea(
        usuario,
        encargoId,
        lineaId,
        proveedorId,
        codigo,
      ),
    );
    _avisar();
  }

  /// Lo que se escribió para [linea] y no se ha guardado. Nulo si no hay o si ya es su precio.
  PrecioPropuesto? propuesto(LineaDeEncargo linea) {
    final propuesto = _base.preciosPropuestos(_usuario)[linea.id];
    return propuesto?.precio == linea.precio ? null : propuesto;
  }

  /// Recuerda en el dispositivo un precio sin cambiar el del Cliente; nulo lo olvida.
  /// No avisa a las pantallas: se llama con cada tecla.
  void proponer(LineaDeEncargo linea, Decimal? precio) => _guardarPropuesto(
    _usuario,
    linea.id,
    precio == null
        ? null
        : PrecioPropuesto(precio: precio, sobre: linea.precio),
  );

  void _guardarPropuesto(
    Usuario usuario,
    String lineaId,
    PrecioPropuesto? propuesto,
  ) => _base.guardarPreciosPropuestos(
    usuario,
    {..._base.preciosPropuestos(usuario)}
      ..remove(lineaId)
      ..addAll({lineaId: ?propuesto}),
  );

  /// Aparta una cosa que ya llegó. Pide conexión.
  Future<void> marcarLlego(String encargoId, String lineaId) async {
    final usuario = _usuario;
    recordar(usuario, await _api.marcarLlego(usuario, encargoId, lineaId));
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

  /// Uno que ya subió: en la copia de cada Usuario, para que quien entre después sin conexión sepa lo que falta.
  void recordarAnticipo(OperacionPendiente op) {
    final anticipo = Anticipo.deLaCola(op);
    for (final u in {..._base.usuarios(), op.usuario}) {
      if (u.negocioId != op.usuario.negocioId) continue;
      final encargo = _base
          .encargos(u)
          .where((e) => e.id == op.datos['encargoId'])
          .firstOrNull;
      if (encargo == null ||
          encargo.anticipos.any((a) => a.id == anticipo.id)) {
        continue;
      }
      recordar(u, encargo.conAnticipos([...encargo.anticipos, anticipo]));
    }
  }

  /// Guarda uno solo en lo bajado, en su lugar o de primero.
  void recordar(Usuario usuario, Encargo encargo) {
    final guardados = _base.encargos(usuario);
    final donde = guardados.indexWhere((e) => e.id == encargo.id);
    donde < 0 ? guardados.insert(0, encargo) : guardados[donde] = encargo;
    _base.guardarEncargos(usuario, guardados);
    if (_caja.usuario == usuario) _bajados = guardados;
  }
}
