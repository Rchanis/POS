import 'package:decimal/decimal.dart';

import 'api.dart';
import 'api_inventario.dart';
import 'base_local.dart';
import 'caja.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';
import 'dinero_del_viaje.dart';
import 'encargo.dart';
import 'id.dart';
import 'lista_de_compras.dart';
import 'precio_confirmado.dart';
import 'revision_de_precios.dart';

/// Un cambio a la lista que no subió.
typedef CambioQueNoSubio = ({
  OperacionPendiente op,
  CambioDeLista cambio,
  String? nombre,
  Decimal? cantidad,
});

/// La parte de la [Caja] que lleva la Lista de compras. Trae precios de compra: para un Cajero no hay nada.
class ComprasDeCaja {
  ComprasDeCaja(this._caja, this._api, this._base, this._avisar) {
    _caja.cola.alSubir[_tipo] = _subido;
    dinero = DineroDeCaja(_caja, _api, _base, _avisar);
  }

  static const _tipo = 'lista_de_compras';

  final Caja _caja;
  final Api _api;
  final BaseLocal _base;

  /// Algo cambió aquí: lo que venga bajando ya es viejo.
  final void Function() _avisar;

  /// El efectivo, los gastos y lo que se espera ganar.
  late final DineroDeCaja dinero;

  DatosDeLista? _datos;

  /// Los cambios que van por su ruta, de uno en uno: si se cruzaran, podría quedar el anterior.
  final Set<String> _enCamino = {};
  Future<void> _anterior = Future.value();

  Usuario get _usuario => _caja.usuario!;

  bool get _esDueno => _caja.usuario?.esDueno ?? false;

  /// Lo que bajó; nulo para el Cajero, con Compras apagada o si todavía no baja.
  DatosDeLista? get datos =>
      _esDueno && _caja.encendida(Funcion.compras) ? _datos : null;

  void abrir() => _datos = _esDueno ? _base.listaDeCompras(_usuario) : null;

  void cerrar() => _datos = null;

  /// Nulo si a este Usuario no le toca o si Compras está apagada.
  Future<DatosDeLista?> bajar(
    Usuario usuario,
    Configuracion configuracion,
  ) async {
    if (!usuario.esDueno ||
        !configuracion.funciones.contains(Funcion.compras)) {
      return null;
    }
    try {
      return await _api.listaDeCompras(usuario);
    } on Rechazo catch (rechazo) {
      if (rechazo.codigo != 'funcion_apagada') rethrow;
      return null; // la apagaron en este momento
    }
  }

  void poner(DatosDeLista datos) => guardar(_usuario, datos);

  /// En la copia de ese Dueño y, si es quien está, también a la vista.
  void guardar(Usuario usuario, DatosDeLista datos) {
    _base.guardarListaDeCompras(usuario, datos);
    if (_caja.usuario == usuario) _datos = datos;
  }

  /// Los de la cola que todavía cuentan, del más viejo al más nuevo.
  List<(OperacionPendiente, CambioDeLista)> get _porSubir => [
    for (final op in _caja.cola.de(_tipo))
      if (op.rechazo == null || op.rechazo == fallaDelServidor)
        (op, CambioDeLista.deJson(op.datos)),
  ];

  /// Algo de la lista todavía no llega al servidor.
  bool get hayPorSubir => _porSubir.isNotEmpty;

  /// Cuando contesta el servidor lo que va por su ruta.
  Future<void> get alTerminarLoEnCamino => _anterior;

  /// Algo espera en la cola: lo que siga también va por ella, para no llegar antes.
  bool get _hayEnEspera => _porSubir.any((p) => !_enCamino.contains(p.$1.id));

  /// Lo que bajó más lo hecho en este dispositivo.
  Map<Cosa, LineaDelViaje> get _lineas {
    final lineas = {...?datos?.lineas};
    for (final (_, c) in _porSubir) {
      lineas[c.cosa] = (lineas[c.cosa] ?? LineaDelViaje(c.cosa)).con(c);
    }
    return lineas;
  }

  /// Los Encargos con lo que este dispositivo ya sabe que se compró o se quitó.
  List<Encargo> conLoMarcado(List<Encargo> encargos) {
    if (datos == null) return encargos;
    final lineas = _lineas;
    LineaDeEncargo marcada(Encargo encargo, LineaDeEncargo linea) {
      final marca = lineas[cosaDeEncargo(encargo.id, linea.id)]?.marca;
      final seMueve =
          linea.estado == EstadoDeLinea.pendiente ||
          linea.estado == EstadoDeLinea.comprado;
      if (marca == null || !seMueve) return linea;
      return linea.enEstado(
        marca.estado == EstadoEnLista.comprado
            ? EstadoDeLinea.comprado
            : EstadoDeLinea.pendiente,
      );
    }

    return [
      for (final e in encargos)
        e.conLineas([for (final l in e.lineas) marcada(e, l)]),
    ];
  }

  /// Toda la lista: primero lo de Encargos, del más viejo al más nuevo, y después lo de la tienda por nombre.
  List<CosaPorComprar> get cosas {
    final datos = this.datos;
    if (datos == null) return const [];
    final lineas = _lineas;
    final porSubir = {for (final (_, c) in _porSubir) c.cosa};
    return [
      for (final e in _caja.encargos.lista.reversed)
        if (e.porSubir?.rechazo == null ||
            e.porSubir?.rechazo == fallaDelServidor)
          for (final l in e.lineas) ?_deEncargo(datos, lineas, porSubir, e, l),
      for (final p in _caja.productos) ?_deLaTienda(datos, lineas, porSubir, p),
    ];
  }

  CosaPorComprar? _deEncargo(
    DatosDeLista datos,
    Map<Cosa, LineaDelViaje> lineas,
    Set<Cosa> porSubir,
    Encargo encargo,
    LineaDeEncargo linea,
  ) {
    final cosa = cosaDeEncargo(encargo.id, linea.id);
    final delViaje = lineas[cosa] ?? LineaDelViaje(cosa);
    final porComprar =
        linea.estado == EstadoDeLinea.pendiente ||
        linea.estado == EstadoDeLinea.comprado;
    // Con Encargos apagada solo queda lo comprado de uno cancelado, que ahora es para la tienda.
    final va = _caja.encendida(Funcion.encargos)
        ? porComprar || delViaje.comprada
        : delViaje.comprada && linea.estado == EstadoDeLinea.cancelado;
    if (!va) return null;
    final proveedorId =
        _proveedor(datos, delViaje, linea.productoId) ??
        // De algo que no es Producto solo se sabe dónde tiene código.
        (delViaje.comprada ? null : linea.codigos.firstOrNull?.proveedorId);
    final confirmado = _confirmado(
      _dondeSeConfirma(cosa),
      delViaje,
      proveedorId,
    );
    final ultimo = _ultimoPrecio(datos, linea.productoId, proveedorId);
    final producto = linea.estado == EstadoDeLinea.cancelado
        ? _caja.productos.where((p) => p.id == linea.productoId).firstOrNull
        : null;
    return CosaPorComprar(
      cosa: cosa,
      nombre: linea.descripcion,
      cantidad: linea.cantidad,
      estado: delViaje.marca?.estado ?? EstadoEnLista.porComprar,
      proveedorId: proveedorId,
      precio: delViaje.marca?.precio,
      precioAnterior: confirmado?.precio ?? ultimo ?? linea.costoEstimado,
      confirmado: confirmado,
      referencia: confirmado != null
          ? Referencia.confirmado
          : ultimo != null
          ? Referencia.ultimoPrecio
          : linea.costoEstimado != null
          ? Referencia.costoEstimado
          : null,
      // Cancelado y del catálogo: se vende como lo demás de la tienda.
      precioDeVenta: producto?.precio ?? linea.precio,
      codigo: _codigo(switch (linea.productoId) {
        final id? => _caja.codigos.deProducto(id),
        null => linea.codigos,
      }, proveedorId),
      porSubir: porSubir.contains(cosa),
      encargo: encargo,
      linea: linea,
    );
  }

  CosaPorComprar? _deLaTienda(
    DatosDeLista datos,
    Map<Cosa, LineaDelViaje> lineas,
    Set<Cosa> porSubir,
    Producto producto,
  ) {
    final cosa = cosaDeLaTienda(producto.id);
    final delViaje = lineas[cosa] ?? LineaDelViaje(cosa);
    final hay = datos.existencias[producto.id] ?? Decimal.zero;
    final minimo = datos.minimos[producto.id];
    final agregada = delViaje.deLaTienda?.agregado ?? false;
    if (!existenciasBajas(hay, minimo) && !agregada && !delViaje.comprada) {
      return null;
    }
    final proveedorId = _proveedor(datos, delViaje, producto.id);
    final confirmado = _confirmado(cosa, delViaje, proveedorId);
    final ultimo = _ultimoPrecio(datos, producto.id, proveedorId);
    return CosaPorComprar(
      cosa: cosa,
      nombre: producto.nombre,
      cantidad:
          delViaje.marca?.cantidad ??
          delViaje.deLaTienda?.cantidad ??
          cantidadSugerida(hay, minimo),
      estado: delViaje.marca?.estado ?? EstadoEnLista.porComprar,
      proveedorId: proveedorId,
      precio: delViaje.marca?.precio,
      precioAnterior: confirmado?.precio ?? ultimo,
      confirmado: confirmado,
      referencia: confirmado != null
          ? Referencia.confirmado
          : ultimo != null
          ? Referencia.ultimoPrecio
          : null,
      precioDeVenta: producto.precio,
      codigo: _codigo(_caja.codigos.deProducto(producto.id), proveedorId),
      agregada: agregada,
      porSubir: porSubir.contains(cosa),
    );
  }

  /// Comprada: donde se compró. Si no, el elegido para este Viaje o el habitual.
  String? _proveedor(
    DatosDeLista datos,
    LineaDelViaje delViaje,
    String? productoId,
  ) {
    if (delViaje.comprada) return delViaje.marca!.proveedorId;
    return delViaje.proveedorId ??
        (productoId == null
            ? null
            : datos.proveedores
                  .deProducto(productoId)
                  .where((p) => p.habitual)
                  .firstOrNull
                  ?.proveedorId);
  }

  String? _codigo(List<CodigoEnProveedor> codigos, String? proveedorId) =>
      codigos.where((c) => c.proveedorId == proveedorId).firstOrNull?.codigo;

  /// Lo comprado se compara con lo que se había confirmado antes de comprarlo.
  PrecioConfirmado? _confirmado(
    Cosa cosa,
    LineaDelViaje delViaje,
    String? proveedorId,
  ) => switch (delViaje.compradoEn) {
    final en? => _caja.confirmados.alComprar(cosa, proveedorId, en),
    null => _caja.confirmados.vigente(cosa, proveedorId),
  };

  /// Cuándo se compró algo en ese Proveedor en el Viaje abierto, si ya se escribió lo pagado. Un Producto cuenta
  /// también si fue para un Encargo.
  Iterable<DateTime> pagadoEn(Cosa cosa, String proveedorId) => [
    for (final linea in _lineas.values)
      if (linea.marca case Marca(precio: _?, proveedorId: final suyo)
          when suyo == proveedorId && _dondeSeConfirma(linea.cosa) == cosa)
        ?linea.compradoEn,
  ];

  /// La línea de un Encargo que es un Producto usa lo confirmado del Producto.
  Cosa _dondeSeConfirma(Cosa cosa) {
    if (cosa.productoId != null) return cosa;
    final productoId = _caja.encargos.lista
        .where((e) => e.id == cosa.encargoId)
        .expand((e) => e.lineas)
        .where((l) => l.id == cosa.lineaId)
        .firstOrNull
        ?.productoId;
    return productoId == null ? cosa : cosaDeLaTienda(productoId);
  }

  Decimal? _ultimoPrecio(
    DatosDeLista datos,
    String? productoId,
    String? proveedorId,
  ) => productoId == null
      ? null
      : datos.proveedores
            .deProducto(productoId)
            .where((p) => p.proveedorId == proveedorId)
            .firstOrNull
            ?.ultimoPrecio;

  /// Las cosas de este Viaje por Proveedor, y al final las que no tienen. Sin lo que no había.
  List<(Proveedor?, List<CosaPorComprar>)> get grupos {
    final van = [
      for (final c in cosas)
        if (c.estado != EstadoEnLista.noHabia) c,
    ];
    return [
      for (final proveedor in [...?datos?.proveedores.proveedores, null])
        if ([
              for (final c in van)
                if (c.proveedorId == proveedor?.id) c,
            ]
            case final suyas when suyas.isNotEmpty)
          (proveedor, suyas),
    ];
  }

  /// Los Productos que se pueden agregar a mano.
  List<Producto> get porAgregar {
    final estan = {for (final c in cosas) c.cosa.productoId};
    return [
      for (final p in _caja.productos)
        if (!estan.contains(p.id)) p,
    ];
  }

  /// Marca como comprado, o corrige lo que ya estaba. Como todo cambio de la lista, se ve en seguida, funciona sin
  /// conexión y, si el servidor contesta que no, lanza [Rechazo].
  Future<void> comprar(
    CosaPorComprar cosa, {
    required Decimal cantidad,
    required String? proveedorId,
    Decimal? precio,
  }) => _hacer(
    cosa.cosa,
    marca: Marca(
      EstadoEnLista.comprado,
      cantidad: cosa.linea == null ? cantidad : null,
      proveedorId: proveedorId,
      precio: precio,
    ),
  );

  /// Queda para el próximo Viaje, sin marcarse como comprada.
  Future<void> noHabia(CosaPorComprar cosa) =>
      _hacer(cosa.cosa, marca: const Marca(EstadoEnLista.noHabia));

  /// Quita la marca de comprado o de que no había.
  Future<void> regresar(CosaPorComprar cosa) =>
      _hacer(cosa.cosa, marca: const Marca(EstadoEnLista.porComprar));

  /// Cambia, solo en este Viaje, dónde se compra y cuánto. La Cantidad de un Encargo no cambia.
  Future<void> planear(
    CosaPorComprar cosa, {
    required Decimal cantidad,
    required String? proveedorId,
  }) async {
    final otroProveedor = proveedorId != cosa.proveedorId;
    final otraCantidad = cosa.linea == null && cantidad != cosa.cantidad;
    if (!otroProveedor && !otraCantidad) return;
    await _hacer(
      cosa.cosa,
      proveedorId: otroProveedor ? proveedorId : null,
      deLaTienda: otraCantidad
          ? DeLaTienda(cantidad: cantidad, agregado: cosa.agregada)
          : null,
    );
  }

  Future<void> agregar(String productoId) {
    final cosa = cosaDeLaTienda(productoId);
    return _hacer(
      cosa,
      deLaTienda: const DeLaTienda(agregado: true),
      // Si antes no había, vuelve a estar por comprar.
      marca: _lineas[cosa]?.marca?.estado == EstadoEnLista.noHabia
          ? const Marca(EstadoEnLista.porComprar)
          : null,
    );
  }

  /// Solo deshace [agregar]: lo que está en o bajo su Mínimo sigue en la lista.
  Future<void> quitarDeLaLista(CosaPorComprar cosa) =>
      _hacer(cosa.cosa, deLaTienda: const DeLaTienda(agregado: false));

  Future<void> _hacer(
    Cosa cosa, {
    Marca? marca,
    String? proveedorId,
    DeLaTienda? deLaTienda,
  }) {
    final usuario = _usuario;
    final cambio = CambioDeLista(
      cosa: cosa,
      en: _momentoPara(cosa),
      viajeId: _datos?.viajeId,
      marca: marca,
      proveedorId: proveedorId,
      deLaTienda: deLaTienda,
    );
    final op = OperacionPendiente(
      id: nuevoId(),
      usuario: usuario,
      tipo: _tipo,
      datos: cambio.aJson(),
    );
    final esperaAlgo =
        _hayEnEspera ||
        _caja.encargos.lista.any(
          (e) => e.id == cosa.encargoId && e.porSubir != null,
        );
    final hecho = _mandar(op, esperaAlgo ? null : () => _porSuRuta(op, cambio));
    // Se ve sin esperar al servidor: ya está guardado en el dispositivo.
    _caja.cola.leer();
    _avisar();
    return hecho;
  }

  Future<void> _mandar(
    OperacionPendiente op,
    Future<void> Function()? ruta,
  ) async {
    try {
      await _caja.cola.hacer(op, ruta: ruta);
    } on Rechazo catch (rechazo) {
      // Lo cerraron en otro dispositivo: hay que ver el siguiente.
      if (_deViajeCerrado(rechazo.codigo)) _caja.sincronizar().ignore();
      rethrow;
    } finally {
      _enCamino.remove(op.id);
    }
  }

  /// La hora de este dispositivo, pero siempre después de lo que aquí se veía, por si algún reloj está mal.
  DateTime _momentoPara(Cosa cosa) {
    final ahora = DateTime.now().toUtc();
    final visto = _lineas[cosa];
    final de = _dondeSeConfirma(cosa);
    final ultimo = [
      ?visto?.marcaEn,
      ?visto?.proveedorEn,
      ?visto?.deLaTiendaEn,
      for (final c in _datos?.confirmados ?? const <PrecioConfirmado>[])
        if (c.cosa == de) c.en,
    ].fold(ahora, (a, b) => b.isAfter(a) ? b : a);
    return ultimo == ahora
        ? ahora
        : ultimo.add(const Duration(milliseconds: 1));
  }

  Future<void> _porSuRuta(OperacionPendiente op, CambioDeLista cambio) {
    _enCamino.add(op.id);
    final turno = _anterior.then((_) async {
      try {
        if (_caja.sinConexion || _hayEnEspera) throw const SinConexion();
        final linea = await _api.cambiarLista(op.usuario, op.id, cambio);
        _recordar(op.usuario, linea);
        _quitarReemplazadas(op, cambio);
      } on SinConexion {
        _enCamino.remove(op.id); // ahora espera en la cola
        rethrow;
      }
    });
    _anterior = turno.then((_) {}, onError: (_) {});
    return turno;
  }

  void _subido(OperacionPendiente op) {
    final cambio = CambioDeLista.deJson(op.datos);
    final antes = _base.listaDeCompras(op.usuario)?.lineas[cambio.cosa];
    _recordar(op.usuario, (antes ?? LineaDelViaje(cambio.cosa)).con(cambio));
    _quitarReemplazadas(op, cambio);
  }

  void _recordar(Usuario usuario, LineaDelViaje linea) {
    for (final u in {usuario, ?_caja.usuario}) {
      if (!u.esDueno || u.negocioId != usuario.negocioId) continue;
      if (_base.listaDeCompras(u) case final guardados?) {
        guardar(u, guardados.conLinea(linea));
      }
    }
  }

  static bool _deViajeCerrado(String? codigo) =>
      codigo == 'viaje_cerrado' || codigo == 'ya_entro';

  /// Lo que antes no subió de la misma cosa ya no hace falta: se volvió a marcar.
  /// Lo de un Viaje que se cerró es otra compra: se queda hasta que la persona decida.
  void _quitarReemplazadas(OperacionPendiente op, CambioDeLista cambio) {
    for (final vieja in _base.cola(op.usuario.negocioId)) {
      if (vieja.id == op.id) return;
      if (vieja.tipo == _tipo &&
          !_deViajeCerrado(vieja.rechazo) &&
          cambio.reemplazaA(CambioDeLista.deJson(vieja.datos))) {
        _base.quitar(vieja.id);
      }
    }
  }

  /// Los que no subieron, aunque Compras ya esté apagada.
  List<CambioQueNoSubio> get rechazados {
    if (!_esDueno) return const [];
    return [
      for (final op in _caja.cola.de(_tipo))
        if (op.rechazo != null) _queNoSubio(op),
    ];
  }

  CambioQueNoSubio _queNoSubio(OperacionPendiente op) {
    final cambio = CambioDeLista.deJson(op.datos);
    final linea = _caja.encargos.lista
        .where((e) => e.id == cambio.cosa.encargoId)
        .expand((e) => e.lineas)
        .where((l) => l.id == cambio.cosa.lineaId)
        .firstOrNull;
    final producto = _caja.productos
        .where((p) => p.id == cambio.cosa.productoId)
        .firstOrNull;
    return (
      op: op,
      cambio: cambio,
      nombre: linea?.descripcion ?? producto?.nombre,
      cantidad:
          linea?.cantidad ??
          cambio.marca?.cantidad ??
          cambio.deLaTienda?.cantidad,
    );
  }

  /// Por qué no subió, visto ahora. Lo de un Viaje cerrado que ya se compró en el siguiente no se marca de nuevo:
  /// pisaría esa otra compra.
  String motivo(CambioQueNoSubio fallido) =>
      fallido.op.rechazo == 'viaje_cerrado' &&
          (_lineas[fallido.cambio.cosa]?.comprada ?? false)
      ? 'ya_comprada'
      : fallido.op.rechazo!;

  /// Lo que ya entró se volvería a rechazar, y lo ya comprado otra vez se corrige en la lista.
  bool sePuedeReintentar(CambioQueNoSubio fallido) =>
      !const {'ya_entro', 'ya_comprada'}.contains(motivo(fallido));

  /// Vuelve a intentar uno que no subió. Si perdió contra un cambio más nuevo o su Viaje ya
  /// se cerró, lo hace de nuevo, ahora. Si tampoco se puede, sigue aquí.
  Future<void> reintentar(CambioQueNoSubio fallido) async {
    switch (motivo(fallido)) {
      case 'cambio_mas_nuevo' || 'otro_precio_mas_nuevo' || 'viaje_cerrado':
        break;
      case 'ya_comprada':
        throw const Rechazo('ya_comprada');
      default:
        return _caja.cola.reintentar(fallido.op.id);
    }
    final CambioDeLista(:cosa, :marca) = fallido.cambio;
    await _hacer(cosa, marca: marca);
    _caja.cola.descartar(fallido.op.id);
  }

  /// Nulo lo quita. Pide conexión.
  Future<void> ponerMinimo(String productoId, Decimal? minimo) async {
    final usuario = _usuario;
    await _api.ponerMinimo(usuario, productoId, minimo);
    if (_base.listaDeCompras(usuario) case final guardados?) {
      guardar(usuario, guardados.conMinimo(productoId, minimo));
    }
    _avisar();
  }

  /// El código de un Producto en un Proveedor. Nulo lo quita. Pide conexión.
  Future<void> ponerCodigo(
    String productoId,
    String proveedorId,
    String? codigo,
  ) async {
    final usuario = _usuario;
    await _api.ponerCodigoDeProducto(usuario, productoId, proveedorId, codigo);
    if (_base.listaDeCompras(usuario) case final guardados?) {
      guardar(
        usuario,
        guardados.conCodigoDeProducto(productoId, proveedorId, codigo),
      );
    }
    _avisar();
    _caja
        .sincronizar()
        .ignore(); // quizá ese Proveedor es nuevo para el Producto
  }

  /// Ver ConfirmadosDeCaja. Pide conexión.
  Future<void> confirmarPrecio(
    Cosa cosa,
    String proveedorId,
    Decimal precio,
  ) async {
    final usuario = _usuario;
    final confirmado = await _api.confirmarPrecio(
      usuario,
      cosa,
      proveedorId,
      precio,
    );
    if (_base.listaDeCompras(usuario) case final guardados?) {
      guardar(usuario, guardados.conConfirmado(confirmado));
    }
    _avisar();
  }
}
