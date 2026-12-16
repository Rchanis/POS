import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../api/api_pos.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';
import '../local/base_local.dart';
import 'diseno_caja.dart';
import 'fotos.dart';
import 'pin.dart';
import 'texto.dart';
import 'turno.dart';
import 'venta.dart';

export 'turno.dart';

/// El Usuario que está usando la Caja.
class UsuarioCaja {
  const UsuarioCaja({required this.id, required this.nombre, required this.rol});

  factory UsuarioCaja.deJson(Map<String, Object?> j) =>
      UsuarioCaja(id: j['id'] as String, nombre: j['nombre'] as String, rol: j['rol'] as String);

  final String id;
  final String nombre;
  final String rol;

  bool get esDueno => rol == 'Dueno';

  Map<String, Object?> aJson() => {'id': id, 'nombre': nombre, 'rol': rol};
}

/// Los datos fiscales del Negocio que salen en el Ticket.
class DatosFiscales {
  const DatosFiscales({
    this.nit,
    this.razonSocial,
    this.nombreComercial,
    this.establecimiento,
    this.direccion,
    this.fraseIsr,
    this.logo,
  });

  factory DatosFiscales.deJson(Map<String, Object?> j) => DatosFiscales(
        nit: j['nit'] as String?,
        razonSocial: j['razonSocial'] as String?,
        nombreComercial: j['nombreComercial'] as String?,
        establecimiento: j['establecimiento'] as String?,
        direccion: j['direccion'] as String?,
        fraseIsr: j['fraseIsr'] as String?,
        logo: j['logo'] as String?,
      );

  final String? nit;
  final String? razonSocial;
  final String? nombreComercial;
  final String? establecimiento;
  final String? direccion;
  final String? fraseIsr;

  /// PNG en base64.
  final String? logo;

  Map<String, Object?> aJson() => {
        'nit': nit,
        'razonSocial': razonSocial,
        'nombreComercial': nombreComercial,
        'establecimiento': establecimiento,
        'direccion': direccion,
        'fraseIsr': fraseIsr,
        'logo': logo,
      };
}

/// En qué etapa está el pago del Negocio. Borrado se trata como Solo consulta.
enum EstadoDePago {
  normal('Normal'),
  gracia('Gracia'),
  soloConsulta('SoloConsulta');

  const EstadoDePago(this.codigo);

  final String codigo;

  static EstadoDePago deCodigo(String? codigo) => switch (codigo) {
        'Gracia' => gracia,
        'SoloConsulta' || 'Borrado' => soloConsulta,
        _ => normal,
      };

  bool get vende => this != soloConsulta;
}

/// La configuración que la Caja bajó del servidor.
class ConfiguracionCaja {
  const ConfiguracionCaja({
    required this.nombreNegocio,
    required this.nombreCaja,
    required this.serie,
    required this.regimen,
    this.datosFiscales,
    this.metodosPago = const [MetodoPago(nombre: Pago.metodoEfectivo, encendido: true, pideComprobante: false)],
    this.altaRapidaAlVender = false,
    this.limiteFiadoBloquea = false,
    this.diasAvisoDevolucion = 30,
    this.guiaPendiente = false,
    this.estadoDePago = EstadoDePago.normal,
    this.diasParaSoloConsulta,
  });

  factory ConfiguracionCaja.deJson(Map<String, Object?> j) => ConfiguracionCaja(
        nombreNegocio: j['nombreNegocio'] as String,
        nombreCaja: j['nombreCaja'] as String,
        serie: j['serie'] as String,
        regimen: Regimen.deCodigo(j['regimen'] as String),
        datosFiscales: j['datosFiscales'] == null ? null : DatosFiscales.deJson(j['datosFiscales'] as Map<String, Object?>),
        metodosPago: [
          for (final m in (j['metodosPago'] as List<Object?>? ?? const []).cast<Map<String, Object?>>()) MetodoPago.deJson(m),
        ],
        altaRapidaAlVender: j['altaRapidaAlVender'] as bool? ?? false,
        limiteFiadoBloquea: j['limiteFiadoBloquea'] as bool? ?? false,
        diasAvisoDevolucion: j['diasAvisoDevolucion'] as int? ?? 30,
        guiaPendiente: j['guiaPendiente'] as bool? ?? false,
        estadoDePago: EstadoDePago.deCodigo(j['estadoDePago'] as String?),
        diasParaSoloConsulta: j['diasParaSoloConsulta'] as int?,
      );

  /// En gracia se vende con aviso; en Solo consulta no se vende ni se abre Turno.
  final EstadoDePago estadoDePago;

  /// En gracia: los días que faltan para pasar a Solo consulta.
  final int? diasParaSoloConsulta;

  /// Al Dueño le falta un paso obligatorio de la Guía de inicio: no se vende en ningún dispositivo.
  final bool guiaPendiente;

  /// Al devolver una Venta más vieja, se avisa sin bloquear.
  final int diasAvisoDevolucion;

  /// Al pasar el Límite de Fiado: false avisa, true bloquea la parte que lo pasa (solo con conexión).
  final bool limiteFiadoBloquea;

  /// El Cajero puede hacer Alta rápida con Autorización del Dueño.
  final bool altaRapidaAlVender;

  /// Los métodos de pago del Negocio (encendidos y apagados).
  final List<MetodoPago> metodosPago;

  final DatosFiscales? datosFiscales;

  final String nombreNegocio;
  final String nombreCaja;

  /// Serie de Tickets de la Caja ("C1").
  final String serie;

  /// Régimen del Negocio; cada Venta guarda una copia.
  final Regimen regimen;

  Map<String, Object?> aJson() => {
        'nombreNegocio': nombreNegocio,
        'nombreCaja': nombreCaja,
        'serie': serie,
        'regimen': regimen.codigo,
        'datosFiscales': datosFiscales?.aJson(),
        'metodosPago': [for (final m in metodosPago) m.aJson()],
        'altaRapidaAlVender': altaRapidaAlVender,
        'limiteFiadoBloquea': limiteFiadoBloquea,
        'diasAvisoDevolucion': diasAvisoDevolucion,
        'guiaPendiente': guiaPendiente,
        'estadoDePago': estadoDePago.codigo,
        'diasParaSoloConsulta': diasParaSoloConsulta,
      };
}

/// Cómo terminó un intento de sincronizar.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({required this.conectado, this.dadoDeBaja = false});

  final bool conectado;

  /// El Dueño dio de baja este dispositivo: ya subió lo pendiente y borró sus datos.
  final bool dadoDeBaja;
}

/// El motor de la Caja: todo lo que pasa en el dispositivo, debajo de la pantalla.
///
/// Funciona igual con y sin conexión para lo permitido sin internet. La base local es la copia del catálogo y la
/// configuración, y la cola de lo hecho en la Caja.
class MotorCaja {
  MotorCaja({
    required this.api,
    required this.base,
    required this.dispositivo,
    this.usuario,
    DateTime Function()? ahora,
    AlmacenFotos? fotos,
  })  : _ahora = ahora ?? DateTime.now,
        fotos = fotos ?? _SinFotos();

  /// Fotos de Comprobante guardadas en el dispositivo hasta que suben.
  final AlmacenFotos fotos;

  final ApiPos api;
  final BaseLocal base;
  final DispositivoApi dispositivo;
  final DateTime Function() _ahora;

  /// Quién está usando la Caja ahora; null mientras espera PIN.
  UsuarioCaja? usuario;

  UsuarioCaja get _quien => usuario ?? (throw const SinUsuario());

  /// La Venta que se está armando. Vive en memoria hasta que se cobra.
  final ventaEnCurso = VentaEnCurso();

  static const _productos = 'productos';
  static const _categorias = 'categorias';
  static const _caja = 'caja';
  static const _ventas = 'ventas';
  static const _cola = 'cola';
  static const _movimientos = 'movimientos';
  static const _cortes = 'cortes';
  static const _abonos = 'abonos';
  static const _devoluciones = 'devoluciones';
  static const _uuid = Uuid();

  /// Las operaciones que cambian la base se hacen de a una, para que la numeración no se cruce.
  Future<void> _ultima = Future.value();

  Future<T> _enOrden<T>(Future<T> Function() accion) {
    final resultado = _ultima.then((_) => accion());
    _ultima = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  /// Sube la cola y baja los cambios del servidor. Sin conexión no falla: devuelve `conectado: false`.
  Future<ResultadoSincronizacion> sincronizar() async {
    final intento = ++_intentos;
    try {
      await _subir();
      await _bajar();
      await _anotarSincronizacion();
      _anotarConexion(intento, true);
      return const ResultadoSincronizacion(conectado: true);
    } on ErrorApi catch (e) {
      if (e.estado != 410 || e.codigo != 'dado_de_baja') rethrow;
      // Solo se borra cuando ya no queda nada en la cola: lo pendiente sube primero.
      if ((await base.todos(_cola)).isNotEmpty) return const ResultadoSincronizacion(conectado: true);
      await _enOrden(base.borrarTodo);
      _anotarConexion(intento, true);
      alDarseDeBaja?.call();
      return const ResultadoSincronizacion(conectado: true, dadoDeBaja: true);
    } on SinConexion {
      _anotarConexion(intento, false);
      return const ResultadoSincronizacion(conectado: false);
    }
  }

  /// Se llama cuando este dispositivo resultó dado de baja y ya borró sus datos.
  void Function()? alDarseDeBaja;

  /// Si el último intento de hablar con el servidor tuvo conexión. Sin conexión, el Límite de Fiado solo avisa.
  bool get conectado => _conectado;
  bool _conectado = false;
  int _intentos = 0;
  int _ultimoAnotado = 0;

  /// Un intento viejo que termina tarde no pisa lo que supo uno más nuevo.
  void _anotarConexion(int intento, bool hubo) {
    if (intento < _ultimoAnotado) return;
    _ultimoAnotado = intento;
    _conectado = hubo;
  }

  /// Aviso a partir de cuántas horas sin sincronizar (parámetro).
  static const avisoSinSincronizarDespues = Duration(hours: 24);

  /// Cuántas Ventas faltan por subir, si la Caja lleva [despues] sin sincronizar y tiene algo pendiente; si no, null.
  Future<int?> avisoSinSincronizar({Duration despues = avisoSinSincronizarDespues}) async {
    final ventas = (await base.todos(_cola)).where((o) => o['tipo'] == 'venta').length;
    if (ventas == 0) return null;
    final ultima = await _ultimaSincronizacion();
    if (ultima != null && _ahora().difference(ultima) < despues) return null;
    return ventas;
  }

  Future<DateTime?> _ultimaSincronizacion() async {
    final json = await base.leer(_caja, 'ultimaSincronizacion');
    return json == null ? null : DateTime.parse(json['en'] as String);
  }

  Future<void> _anotarSincronizacion() =>
      base.guardar(_caja, 'ultimaSincronizacion', {'en': _ahora().toUtc().toIso8601String()});

  /// Cuántas operaciones esperan subir.
  Future<int> pendientesDeSubir() async => (await base.todos(_cola)).length;

  /// Espera a que termine la subida en segundo plano que dispararon las últimas operaciones.
  Future<void> esperarSubida() async {
    while (_subiendo != null) {
      await _subiendo;
    }
  }

  Future<void>? _subiendo;

  /// Después de encolar algo, lo sube sin esperar. Sin conexión queda en la cola para la siguiente vez.
  void _subirEnSegundoPlano() {
    if (_subiendo != null) {
      _otraVuelta = true;
      return;
    }
    _subiendo = () async {
      do {
        _otraVuelta = false;
        final intento = ++_intentos;
        try {
          await _subir();
          _anotarConexion(intento, true);
        } on SinConexion {
          _anotarConexion(intento, false);
          break;
        } on ErrorApi {
          break;
        }
      } while (_otraVuelta);
    }()
        .whenComplete(() => _subiendo = null);
  }

  bool _otraVuelta = false;
  static const _tamanoDeLote = 50;

  Future<void> _ultimaSubida = Future.value();

  /// Una subida a la vez: si dos leyeran la misma cola, mandarían las mismas operaciones dos veces.
  Future<void> _subir() {
    final resultado = _ultimaSubida.then((_) => _subirLotes());
    _ultimaSubida = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  /// Sube la cola en lotes, en orden. Lo aceptado sale de la cola; lo rechazado se aparta con su motivo.
  Future<void> _subirLotes() async {
    while (true) {
      final lote = [for (final o in (await base.todos(_cola)).take(_tamanoDeLote)) await _paraSubir(o)];
      if (lote.isEmpty) return;
      final respuesta = await api.postCaja('/subida', {'operaciones': lote}) as Map<String, Object?>;
      final aceptadas = (respuesta['aceptadas'] as List<Object?>).cast<String>();
      final rechazadas = (respuesta['rechazadas'] as List<Object?>? ?? const []).cast<Map<String, Object?>>();
      await base.escribir([
        for (final id in aceptadas) Borrar(_cola, id),
        for (final r in rechazadas) ...[
          Borrar(_cola, r['id'] as String),
          Guardar('rechazadas', r['id'] as String, {
            'operacion': lote.firstWhere((o) => o['id'] == r['id'], orElse: () => const {}),
            'motivo': r['motivo'],
          }),
        ],
      ]);
      await _anotarSincronizacion();
      if (aceptadas.isEmpty && rechazadas.isEmpty) return;
    }
  }

  Future<void> _bajar() async {
    final marca = (await base.leer(_caja, 'marca'))?['marca'] as int? ?? 0;
    final pendientes = (await base.todos(_cola)).length;
    final bajada = await api.getCaja('/bajada?marca=$marca&pendientes=$pendientes') as Map<String, Object?>;
    final negocio = bajada['negocio'] as Map<String, Object?>;
    final disp = bajada['dispositivo'] as Map<String, Object?>;
    await base.escribir([
      for (final p in (bajada['productos'] as List<Object?>).cast<Map<String, Object?>>())
        Guardar(_productos, p['id'] as String, p),
      for (final u in (bajada['unidades'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
        Guardar('unidades', u['codigo'] as String, u),
      for (final c in (bajada['categorias'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
        Guardar(_categorias, c['id'] as String, c),
      for (final c in (bajada['clientes'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
        Guardar(_clientes, c['id'] as String, c),
      Guardar(_caja, 'diseno', DisenoCaja.deJson(disp['diseno'] as Map<String, Object?>?).aJson()),
      Guardar(_caja, 'configuracion', ConfiguracionCaja(
        nombreNegocio: negocio['nombre'] as String,
        nombreCaja: disp['nombre'] as String,
        serie: disp['serie'] as String? ?? '',
        regimen: Regimen.deCodigo(negocio['regimen'] as String),
        datosFiscales: negocio['datosFiscales'] == null
            ? null
            : DatosFiscales.deJson(negocio['datosFiscales'] as Map<String, Object?>),
        metodosPago: [
          for (final m in (negocio['metodosPago'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            MetodoPago.deJson(m),
        ],
        altaRapidaAlVender: negocio['altaRapidaAlVender'] as bool? ?? false,
        limiteFiadoBloquea: negocio['limiteFiadoBloquea'] as bool? ?? false,
        diasAvisoDevolucion: negocio['diasAvisoDevolucion'] as int? ?? 30,
        guiaPendiente: negocio['guiaPendiente'] as bool? ?? false,
        estadoDePago: EstadoDePago.deCodigo(negocio['estadoDePago'] as String?),
        diasParaSoloConsulta: negocio['diasParaSoloConsulta'] as int?,
      ).aJson()),
      Guardar(_caja, 'usuarios', {'usuarios': bajada['usuarios'] ?? const []}),
      Guardar(_caja, 'marca', {'marca': bajada['marca']}),
    ]);
  }

  Future<ConfiguracionCaja?> configuracion() async {
    final json = await base.leer(_caja, 'configuracion');
    return json == null ? null : ConfiguracionCaja.deJson(json);
  }

  /// El Diseño de caja que el Dueño eligió para esta Caja.
  Future<DisenoCaja> diseno() async => DisenoCaja.deJson(await base.leer(_caja, 'diseno'));

  Future<List<Categoria>> categorias() async => [for (final c in await base.todos(_categorias)) Categoria.deJson(c)];

  /// Los Productos que la Caja tiene guardados, en el orden en que se crearon.
  Future<List<Producto>> productos() async => [for (final p in await base.todos(_productos)) Producto.deJson(p)];

  /// Busca por nombre, sin importar mayúsculas ni tildes.
  Future<List<Producto>> buscar(String texto) async {
    final buscado = normalizar(texto.trim());
    return [
      for (final p in await productos())
        if (normalizar(p.nombre).contains(buscado) || p.codigos.any((c) => c.contains(buscado))) p,
    ];
  }

  /// El lector de código de barras: agrega 1 de la forma de venta de ese código, sin tocar nada.
  Future<void> escanear(String codigo) async {
    final buscado = codigo.trim();
    for (final producto in await productos()) {
      if (producto.precioAlVender && producto.codigo == buscado) throw PrecioAlVenderEscaneado(producto);
      for (final forma in producto.formasDeVenta) {
        if (forma.codigo == buscado) return agregarForma(forma, Cantidad.entera(1));
      }
    }
    throw CodigoNoRegistrado(buscado);
  }

  // ---------------------------------------------------------------- Usuarios

  static const _maximoIntentos = 5;
  static const _bloqueo = Duration(minutes: 5);

  /// Los Usuarios activos con PIN, para elegir el nombre al entrar.
  Future<List<UsuarioCaja>> usuariosDeLaCaja() async => [
        for (final u in await _usuariosGuardados())
          UsuarioCaja(id: u['id'] as String, nombre: u['nombre'] as String, rol: u['rol'] as String),
      ];

  Future<List<Map<String, Object?>>> _usuariosGuardados() async =>
      ((await base.leer(_caja, 'usuarios'))?['usuarios'] as List<Object?>? ?? const []).cast<Map<String, Object?>>();

  /// "Cambiar Usuario": la Caja queda esperando PIN. La Venta en curso se queda para quien entre.
  void cambiarUsuario() {
    usuario = null;
    api.usarSesion(null);
  }

  /// Entra con nombre y PIN. La primera vez en esta Caja pide internet; después se verifica aquí mismo.
  Future<void> entrar(String usuarioId, String pin) => _enOrden(() async {
        final clave = 'intentos-$usuarioId';
        await _revisarBloqueo(clave);
        final guardado = (await _usuariosGuardados()).where((u) => u['id'] == usuarioId).firstOrNull;
        final conocidos = ((await base.leer(_caja, 'conocidos'))?['ids'] as List<Object?>? ?? const []).cast<String>();
        bool correcto;
        if (guardado == null) {
          correcto = false;
        } else if (conocidos.contains(usuarioId)) {
          correcto = Pin.verificar(pin, guardado['hashPin'] as String?);
        } else {
          try {
            final entrada = await api.postCaja('/entrar', {'usuarioId': usuarioId, 'pin': pin}) as Map<String, Object?>;
            await base.guardar(_caja, 'sesion-$usuarioId', {'token': entrada['token']});
            correcto = true;
          } on SinConexion {
            throw const PrimerInicioPideInternet();
          } on ErrorApi catch (e) {
            if (e.estado != 401) rethrow;
            correcto = false;
          }
        }

        if (!correcto) await _contarFallo(clave);
        await base.escribir([
          Guardar(_caja, clave, {'fallos': 0}),
          if (!conocidos.contains(usuarioId)) Guardar(_caja, 'conocidos', {'ids': [...conocidos, usuarioId]}),
        ]);
        final quien = usuario = UsuarioCaja(id: usuarioId, nombre: guardado!['nombre'] as String, rol: guardado['rol'] as String);
        // Lo que pide conexión (Entradas, buscar Ventas…) va con la sesión de quien está: la API aplica su rol.
        final token = (await base.leer(_caja, 'sesion-$usuarioId'))?['token'] as String?;
        api.usarSesion(token == null
            ? null
            : SesionApi(token: token, negocioId: dispositivo.negocioId, usuarioId: quien.id, rol: quien.rol, nombre: quien.nombre));
      });

  Future<void> _revisarBloqueo(String clave) async {
    final hasta = (await base.leer(_caja, clave))?['hasta'] as String?;
    if (hasta != null && _ahora().isBefore(DateTime.parse(hasta))) throw UsuarioBloqueado(DateTime.parse(hasta));
  }

  /// Cuenta un PIN fallido; al quinto bloquea 5 minutos. Siempre lanza.
  Future<Never> _contarFallo(String clave) async {
    final intentos = await base.leer(_caja, clave) ?? const {};
    final fallos = (intentos['hasta'] != null ? 0 : intentos['fallos'] as int? ?? 0) + 1;
    if (fallos >= _maximoIntentos) {
      final bloqueo = _ahora().add(_bloqueo);
      await base.guardar(_caja, clave, {'fallos': 0, 'hasta': bloqueo.toIso8601String()});
      throw UsuarioBloqueado(bloqueo);
    }
    await base.guardar(_caja, clave, {'fallos': fallos});
    throw PinIncorrecto(_maximoIntentos - fallos);
  }

  // ---------------------------------------------------------------- Autorización del Dueño

  /// Si quien usa la Caja es Dueño, se autoriza solo; si no, null y hay que pedir el PIN de un Dueño.
  Autorizacion? get autorizacionPropia {
    final quien = usuario;
    return quien != null && quien.esDueno ? Autorizacion(duenoId: quien.id, nombre: quien.nombre) : null;
  }

  /// Autorización del Dueño: el PIN de cualquier Dueño en esta Caja, también sin conexión, sin cambiar de Usuario.
  /// Un PIN de Cajero no autoriza. 5 PIN fallidos bloquean las Autorizaciones 5 minutos en esta Caja.
  /// Sirve para todo lo reservado: cambiar precio, descuento, Anulación, Devolución, Fiado, Alta rápida.
  Future<Autorizacion> autorizar(String pin) => _enOrden(() async {
        const clave = 'intentos-autorizacion';
        await _revisarBloqueo(clave);
        for (final u in await _usuariosGuardados()) {
          if (u['rol'] == 'Dueno' && Pin.verificar(pin, u['hashPin'] as String?)) {
            await base.guardar(_caja, clave, {'fallos': 0});
            return Autorizacion(duenoId: u['id'] as String, nombre: u['nombre'] as String);
          }
        }
        return _contarFallo(clave);
      });

  /// Alta rápida desde "código no registrado": nombre, precio y Unidad base, también sin conexión. El Producto queda
  /// en la Caja, sube por la cola antes que la Venta que lo usa, y se agrega 1 a la Venta en curso.
  /// La hace el Dueño; el Cajero solo con el ajuste "Alta rápida al vender" y Autorización del Dueño.
  Future<void> altaRapida({
    required String? codigo,
    required String nombre,
    required Dinero precio,
    required Unidad unidad,
    Autorizacion? autorizacion,
  }) async {
    final quien = _quien;
    if (!quien.esDueno) {
      final permitido = (await configuracion())?.altaRapidaAlVender ?? false;
      if (!permitido || autorizacion == null) throw const AltaRapidaNoPermitida();
    }
    if (nombre.trim().isEmpty) throw const FaltanDatos();
    if (precio.esCero || precio.esNegativo) throw const MontoInvalido();
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    final producto = Producto(
      id: _uuid.v4(),
      nombre: nombre.trim(),
      unidadBase: unidad,
      precio: precio,
      codigo: codigo == null || codigo.trim().isEmpty ? null : codigo.trim(),
    );
    await _enOrden(() => base.escribir([
          Guardar(_productos, producto.id, producto.aJson()),
          ..._encolar('altaRapida', _uuid.v4(), {
            'productoId': producto.id,
            'nombre': producto.nombre,
            'precio': precio.quetzales,
            'unidadBase': unidad.codigo,
            'codigo': producto.codigo,
            'usuarioId': quien.id,
            'autorizadoPor': quien.esDueno ? null : autorizacion!.duenoId,
          }),
        ]));
    _subirEnSegundoPlano();
    await agregarForma(producto.formasDeVenta.single, Cantidad.entera(1));
  }

  /// Cambia el precio por unidad de una línea, con Autorización del Dueño.
  void cambiarPrecio(int indice, Dinero precio, Autorizacion autorizacion) {
    if (precio.esCero || precio.esNegativo) throw const MontoInvalido();
    final linea = ventaEnCurso.lineas[indice];
    linea
      ..totalFijo = null
      ..precioCobrado = precio
      ..autorizadoPor = autorizacion.duenoId;
    if (linea.descuento > linea.subtotal) linea.descuento = Dinero.cero;
  }

  /// Un descuento en quetzales sobre la línea, con Autorización del Dueño. No puede pasar del total de la línea.
  void darDescuento(int indice, Dinero descuento, Autorizacion autorizacion) {
    final linea = ventaEnCurso.lineas[indice];
    if (descuento.esNegativo || descuento > linea.subtotal) throw const MontoInvalido();
    linea
      ..descuento = descuento
      ..autorizadoPor = autorizacion.duenoId;
  }

  /// El Usuario que está en la Caja cambia su propio PIN. Pide conexión; las demás Cajas se enteran al sincronizar.
  Future<void> cambiarPin(String pinActual, String pinNuevo) async {
    final quien = _quien;
    if (!Pin.esValido(pinNuevo)) throw const PinInvalido();
    await api.putCaja('/usuarios/${quien.id}/pin', {'pinActual': pinActual, 'pinNuevo': pinNuevo});
    await sincronizar();
  }

  // ---------------------------------------------------------------- Turno

  Future<Turno?> turnoAbierto() async {
    final json = await base.leer(_caja, 'turno');
    return json == null ? null : Turno(json);
  }

  /// Abre el Turno con su Fondo inicial (puede ser Q0). La apertura sube por la cola.
  Future<Turno> abrirTurno(Dinero fondoInicial) => _enOrden(() async {
        if (await turnoAbierto() != null) throw const TurnoYaAbierto();
        if ((await configuracion())?.estadoDePago.vende == false) throw const NegocioEnSoloConsulta();
        final propuesto = await fondoPropuesto();
        final turno = Turno({
          'id': _uuid.v4(),
          'cajaId': dispositivo.id,
          'abiertoEn': _fechaHora(),
          'abiertoPor': _quien.id,
          'fondoInicial': fondoInicial.quetzales,
          'diferenciaFondo': propuesto == null || propuesto == fondoInicial ? null : (fondoInicial - propuesto).quetzales,
        });
        await base.escribir([
          Guardar(_caja, 'turno', turno.aJson()),
          ..._encolar('aperturaTurno', turno.id, turno.aJson()),
        ]);
        _subirEnSegundoPlano();
        return turno;
      });

  /// Lo que se quedó en la Caja en el último corte, para proponerlo como Fondo inicial.
  Future<Dinero?> fondoPropuesto() async {
    final json = await base.leer(_caja, 'fondoPropuesto');
    return json == null ? null : Dinero.deQuetzales(json['monto'] as num);
  }

  /// Entrada o Salida de efectivo de la gaveta, con su motivo, dentro del Turno abierto.
  Future<void> registrarMovimientoEfectivo(TipoMovimiento tipo, Dinero monto, String motivo) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        if (motivo.trim().isEmpty) throw const FaltaMotivo();
        if (monto.esCero || monto.esNegativo) throw const MontoInvalido();
        final id = _uuid.v4();
        final movimiento = {
          'id': id,
          'turnoId': turno.id,
          'tipo': tipo.name,
          'monto': monto.quetzales,
          'motivo': motivo.trim(),
          'fechaHora': _fechaHora(),
          'usuarioId': _quien.id,
        };
        await base.escribir([Guardar(_movimientos, id, movimiento), ..._encolar('movimientoEfectivo', id, movimiento)]);
        _subirEnSegundoPlano();
      });

  /// Corte de caja a ciegas: se escribe solo el total [contado] y cuánto [seQueda] en la gaveta.
  /// Guarda el esperado, la diferencia (que no bloquea) y cierra el Turno.
  Future<Corte> cortar({required Dinero contado, required Dinero seQueda}) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        if (contado.esNegativo || seQueda.esNegativo || seQueda > contado) throw const MontoInvalido();
        final esperado = await _esperadoEnEfectivo(turno);
        final ventas = [for (final v in await base.todos(_ventas)) if (v['turnoId'] == turno.id && v['estado'] != 'anulada') Venta(v)];
        final abonos = await _abonosDelTurno(turno);
        final pagos = [for (final v in ventas) ...v.pagos];
        final todas = [for (final v in await base.todos(_ventas)) if (v['turnoId'] == turno.id) Venta(v)];
        final anuladas = todas.where((v) => v.estado == 'anulada');
        final movimientos = [for (final m in await base.todos(_movimientos)) if (m['turnoId'] == turno.id) m];
        Dinero sumaDe(TipoMovimiento tipo) => movimientos
            .where((m) => m['tipo'] == tipo.name)
            .fold(Dinero.cero, (s, m) => s + Dinero.deQuetzales(m['monto'] as num));
        final porCajero = <String, (String, int, Dinero)>{};
        for (final v in ventas) {
          final id = v.aJson()['usuarioId'] as String;
          final (_, n, total) = porCajero[id] ?? ('', 0, Dinero.cero);
          porCajero[id] = (v.aJson()['usuarioNombre'] as String? ?? '', n + 1, total + v.total);
        }
        final corte = Corte({
          'abiertoEn': turno.aJson()['abiertoEn'],
          'entradas': sumaDe(TipoMovimiento.entrada).quetzales,
          'salidas': sumaDe(TipoMovimiento.salida).quetzales,
          'anuladas': {'cantidad': anuladas.length, 'total': anuladas.fold(Dinero.cero, (s, v) => s + v.total).quetzales},
          'primerTicket': todas.isEmpty ? null : todas.first.numero,
          'ultimoTicket': todas.isEmpty ? null : todas.last.numero,
          'porCajero': [
            for (final MapEntry(key: id, value: (nombre, n, total)) in porCajero.entries)
              {'usuarioId': id, 'nombre': nombre, 'ventas': n, 'total': total.quetzales},
          ],
          'porMetodo': _totalesPorMetodo([for (final p in pagos) if (p.metodo != Pago.metodoFiado) (p.metodo, p.monto)]),
          'abonosDeFiado': _totalesPorMetodo([for (final a in abonos) (a.metodo, a.monto)]),
          'devoluciones': _totalesPorMetodo([for (final d in await _devolucionesDelTurno(turno)) if (!d.dinero.esCero) (d.metodo, d.dinero)]),
          'vendidoAlFiado': pagos.where((p) => p.metodo == Pago.metodoFiado).fold(Dinero.cero, (s, p) => s + p.monto).quetzales,
          'ventasConComprobantePendiente': [
            for (final v in ventas)
              if (await _comprobantePendiente(v)) v.numero,
          ],
          'id': _uuid.v4(),
          'turnoId': turno.id,
          'cajaId': dispositivo.id,
          'fechaHora': _fechaHora(),
          'usuarioId': _quien.id,
          'fondoInicial': turno.fondoInicial.quetzales,
          'esperado': esperado.quetzales,
          'contado': contado.quetzales,
          'diferencia': (contado - esperado).quetzales,
          'seQueda': seQueda.quetzales,
        });
        await base.escribir([
          Guardar(_cortes, corte.id, corte.aJson()),
          Borrar(_caja, 'turno'),
          Guardar(_caja, 'fondoPropuesto', {'monto': seQueda.quetzales}),
          ..._encolar('corteCaja', corte.id, corte.aJson()),
        ]);
        _subirEnSegundoPlano();
        return corte;
      });

  Future<List<Devolucion>> _devolucionesDelTurno(Turno turno) async =>
      [for (final d in await base.todos(_devoluciones)) if (d['turnoId'] == turno.id) Devolucion(d)];

  Future<List<Abono>> _abonosDelTurno(Turno turno) async =>
      [for (final a in await base.todos(_abonos)) if (a['turnoId'] == turno.id) Abono(a)];

  List<Map<String, Object?>> _totalesPorMetodo(List<(String, Dinero)> montos) {
    final totales = <String, (Dinero, int)>{};
    for (final (metodo, monto) in montos) {
      final (total, operaciones) = totales[metodo] ?? (Dinero.cero, 0);
      totales[metodo] = (total + monto, operaciones + 1);
    }
    return [
      for (final MapEntry(key: metodo, value: (total, operaciones)) in totales.entries)
        {'metodo': metodo, 'total': total.quetzales, 'operaciones': operaciones},
    ];
  }

  Future<bool> _comprobantePendiente(Venta venta) async {
    if (venta.marcas.contains(marcaComprobantePendiente)) return true;
    for (final p in venta.pagos) {
      final ruta = p.comprobante?.foto;
      if (ruta != null && await fotos.leer(ruta) == null) return true;
    }
    return false;
  }

  /// Fondo inicial + efectivo de Ventas (neto del vuelto) + Abonos en efectivo − Devoluciones en efectivo
  /// + Entradas − Salidas.
  /// Las Ventas anuladas no cuentan.
  Future<Dinero> _esperadoEnEfectivo(Turno turno) async {
    var esperado = turno.fondoInicial;
    for (final v in await base.todos(_ventas)) {
      if (v['turnoId'] != turno.id || v['estado'] == 'anulada') continue;
      for (final p in Venta(v).pagos) {
        if (p.metodo == Pago.metodoEfectivo) esperado += p.monto;
      }
    }
    for (final a in await _abonosDelTurno(turno)) {
      if (a.metodo == Pago.metodoEfectivo) esperado += a.monto;
    }
    for (final d in await _devolucionesDelTurno(turno)) {
      if (d.metodo == Pago.metodoEfectivo) esperado -= d.dinero;
    }
    for (final m in await base.todos(_movimientos)) {
      if (m['turnoId'] != turno.id) continue;
      final monto = Dinero.deQuetzales(m['monto'] as num);
      esperado = m['tipo'] == TipoMovimiento.entrada.name ? esperado + monto : esperado - monto;
    }
    return esperado;
  }

  // ---------------------------------------------------------------- Venta en curso

  /// Agrega 1 en la Unidad base (un toque en un Producto por pieza), o suma 1 a su línea. Pide Turno abierto.
  Future<void> agregar(Producto producto) async {
    if (producto.precioAlVender || producto.formasDeVenta.isEmpty) throw const NecesitaPrecio();
    await agregarForma(producto.formasDeVenta.first, Cantidad.entera(1));
  }

  /// Precio al vender: el Cajero escribe el total de la línea (no Q0) y una nota opcional, sin Autorización del Dueño.
  Future<void> agregarConPrecio(Producto producto, Dinero total, {String? nota}) async {
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    if (total.esCero || total.esNegativo) throw const MontoInvalido();
    final forma = FormaDeVenta(
      producto: producto,
      unidad: producto.unidadBase,
      equivalencia: 1,
      precio: producto.precioSugerido ?? total,
    );
    ventaEnCurso.lineas.add(LineaEnCurso(
      forma: forma,
      cantidad: Cantidad.entera(1),
      totalFijo: total,
      precioCobrado: total,
      nota: nota == null || nota.trim().isEmpty ? null : nota.trim(),
    ));
  }

  /// Agrega una Cantidad de una forma de venta. Si ya hay una línea de esa forma, suma a ella.
  Future<void> agregarForma(FormaDeVenta forma, Cantidad cantidad) async {
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    _validarCantidad(cantidad, forma.unidad);
    final existente = ventaEnCurso.lineas
        .where((l) => l.producto.id == forma.producto.id && l.forma.presentacion?.id == forma.presentacion?.id && l.totalFijo == null)
        .firstOrNull;
    if (existente != null) {
      existente.cantidad += cantidad;
    } else {
      ventaEnCurso.lineas.add(LineaEnCurso(forma: forma, cantidad: cantidad));
    }
  }

  /// Venta por monto en una unidad con decimales: calcula la Cantidad y cobra exactamente el monto.
  Future<void> agregarPorMonto(FormaDeVenta forma, Dinero monto) async {
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    if (monto.esCero || monto.esNegativo) throw const MontoInvalido();
    final cantidad = Medidas.cantidadPorMonto(monto, forma.precio, forma.unidad);
    _validarCantidad(cantidad, forma.unidad);
    ventaEnCurso.lineas.add(LineaEnCurso(forma: forma, cantidad: cantidad, totalFijo: monto));
  }

  void _validarCantidad(Cantidad cantidad, Unidad unidad) {
    if (cantidad.esCero || cantidad.esNegativa || !unidad.acepta(cantidad)) throw const CantidadNoPermitida();
  }

  void cambiarCantidad(int indice, Cantidad cantidad) {
    final linea = ventaEnCurso.lineas[indice];
    _validarCantidad(cantidad, linea.unidad);
    linea.cantidad = cantidad;
  }

  void quitarLinea(int indice) => ventaEnCurso.lineas.removeAt(indice);

  void vaciar() => _empezarOtraVenta();

  void _empezarOtraVenta() {
    ventaEnCurso.lineas.clear();
    ventaEnCurso.receptor = const Receptor.consumidorFinal();
    ventaEnCurso.cliente = null;
  }

  // ---------------------------------------------------------------- Clientes y receptor

  static const _clientes = 'clientes';

  /// Busca por nombre o teléfono entre los Clientes que bajaron, sin conexión.
  Future<List<ClienteCaja>> buscarClientes(String texto) async {
    final buscado = normalizar(texto.trim());
    final digitos = texto.replaceAll(RegExp(r'\D'), '');
    return [
      for (final c in await base.todos(_clientes))
        if (c['activo'] != false &&
            (normalizar(c['nombre'] as String).contains(buscado) || (digitos.isNotEmpty && (c['telefono'] as String).contains(digitos))))
          ClienteCaja.deJson(c),
    ];
  }

  /// Registra un Cliente (pide conexión). Si otro tiene ese teléfono lanza [TelefonoRepetido], salvo [aunqueSeRepita].
  Future<ClienteCaja> registrarCliente({
    required String nombre,
    required String telefono,
    String? nitCui,
    String? nota,
    bool aunqueSeRepita = false,
  }) async {
    final Map<String, Object?> json;
    try {
      json = await api.post('/clientes', {
        'nombre': nombre,
        'telefono': telefono,
        'nitCui': nitCui,
        'nota': nota,
        'crearAunqueSeRepita': aunqueSeRepita,
      }) as Map<String, Object?>;
    } on ErrorApi catch (e) {
      if (e.codigo == 'telefono_repetido') throw TelefonoRepetido(ClienteCaja.deJson(e.datos['cliente'] as Map<String, Object?>));
      rethrow;
    }
    await base.guardar(_clientes, json['id'] as String, json);
    return ClienteCaja.deJson(json);
  }

  void ponerReceptor(Receptor receptor) => ventaEnCurso.receptor = receptor;

  /// Cuánto pasaría del Límite del Cliente elegido si se le fía [fiado]; cero si no tiene Límite o cabe.
  Dinero excesoDeLimite(Dinero fiado) {
    final cliente = ventaEnCurso.cliente;
    final limite = cliente?.limiteFiado;
    if (cliente == null || limite == null || fiado.esCero) return Dinero.cero;
    final despues = cliente.saldo + fiado;
    if (!(despues > limite)) return Dinero.cero;
    final exceso = despues - limite;
    return exceso > fiado ? fiado : exceso;
  }

  /// El Dueño activa "Puede fiar" con su PIN en la Caja, también sin conexión; sube por la cola.
  Future<void> activarFiado(ClienteCaja cliente, Autorizacion autorizacion) => _enOrden(() async {
        final activado = cliente.conFiado();
        await base.escribir([
          Guardar(_clientes, cliente.id, activado.aJson()),
          ..._encolar('activarFiado', _uuid.v4(), {'clienteId': cliente.id, 'autorizadoPor': autorizacion.duenoId}),
        ]);
        if (ventaEnCurso.cliente?.id == cliente.id) ventaEnCurso.cliente = activado;
        _subirEnSegundoPlano();
      });

  /// Vende a un Cliente registrado: su NIT o CUI y su nombre van de receptor.
  void elegirCliente(ClienteCaja? cliente) {
    ventaEnCurso
      ..cliente = cliente
      ..receptor = cliente?.receptor ?? const Receptor.consumidorFinal();
  }

  /// Desde Q2,500 a Consumidor Final hace falta NIT o CUI. Solo avisa.
  bool get avisoNitOCui => ventaEnCurso.receptor.esConsumidorFinal && Precio.necesitaNitOCui(ventaEnCurso.total);

  // ---------------------------------------------------------------- Cobro

  /// Cobra la Venta en curso, le da el siguiente número de la serie de la Caja y la deja en la cola de subida.
  /// El vuelto sale solo del efectivo.
  Future<Venta> cobrar(List<Pago> pagos, {Autorizacion? sobreLimite}) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        final lineas = ventaEnCurso.lineas;
        if (lineas.isEmpty) throw const VentaVacia();
        final config = (await configuracion())!;
        if (config.guiaPendiente) throw const GuiaPendiente();
        if (!config.estadoDePago.vende) throw const NegocioEnSoloConsulta();
        // El Cliente se eligió antes; su Saldo pudo cambiar desde entonces (otra Venta, un Abono, una bajada).
        if (ventaEnCurso.cliente case final elegido?) {
          final json = await base.leer(_clientes, elegido.id);
          if (json != null) ventaEnCurso.cliente = ClienteCaja.deJson(json);
        }
        final total = ventaEnCurso.total;
        _validarPagos(pagos, config, total);
        final pagado = pagos.fold(Dinero.cero, (s, p) => s + p.monto);
        if (pagado < total) throw PagoInsuficiente(total - pagado);
        final vuelto = pagado - total;

        final siguiente = await _siguienteNumero();
        // Lo fiado sube el Saldo que la Caja conoce; el Ticket muestra lo fiado y el Saldo nuevo.
        final fiado = pagos.where((p) => p.metodo == Pago.metodoFiado).fold(Dinero.cero, (s, p) => s + p.monto);
        final cliente = ventaEnCurso.cliente;
        final exceso = excesoDeLimite(fiado);
        if (!exceso.esCero && config.limiteFiadoBloquea && conectado && sobreLimite == null) {
          throw LimiteDeFiadoExcedido(fiado - exceso);
        }
        final autorizadaSobreLimite = !exceso.esCero && sobreLimite != null;
        final cuenta = fiado.esCero || cliente == null
            ? null
            : {'saldoAnterior': cliente.saldo.quetzales, 'fiado': fiado.quetzales, 'saldoNuevo': (cliente.saldo + fiado).quetzales};
        final lineasJson = [for (final l in lineas) _lineaJson(l, config.regimen)];
        final venta = Venta({
          'id': _uuid.v4(),
          'cajaId': dispositivo.id,
          'serie': config.serie,
          'numero': _numero(config, siguiente),
          'fechaHora': _fechaHora(),
          'moneda': 'GTQ',
          'regimen': config.regimen.codigo,
          'turnoId': turno.id,
          'usuarioId': _quien.id,
          'usuarioNombre': _quien.nombre,
          'receptor': ventaEnCurso.receptor.aJson(),
          'clienteId': ventaEnCurso.cliente?.id,
          'cuenta': ?cuenta,
          'lineas': lineasJson,
          'pagos': [for (final p in _aplicarVuelto(pagos, vuelto)) p.aJson()],
          'vuelto': vuelto.quetzales,
          'total': total.quetzales,
          ..._totalesDeImpuesto(lineasJson, config.regimen),
          'estado': 'vigente',
          'marcas': <String>[if (autorizadaSobreLimite) 'autorizada sobre el límite'],
          if (autorizadaSobreLimite) 'autorizoSobreLimite': sobreLimite.duenoId,
          'fel': {
            for (final campo in ['estado', 'tipo', 'uuid', 'serie', 'numero', 'certificador', 'numeroAcceso', 'xml'])
              campo: null,
          },
        });
        await base.escribir([
          Guardar(_ventas, venta.id, venta.aJson()),
          Guardar(_caja, 'serie', {'siguiente': siguiente + 1}),
          if (cuenta != null && cliente != null)
            Guardar(_clientes, cliente.id, {
              ...cliente.aJson(),
              'saldo': cuenta['saldoNuevo'],
              'saldoAl': _ahora().toIso8601String(),
            }),
          ..._encolar('venta', venta.id, venta.aJson()),
        ]);
        _empezarOtraVenta();
        _subirEnSegundoPlano();
        return venta;
      });

  Future<int> _siguienteNumero() async => (await base.leer(_caja, 'serie'))?['siguiente'] as int? ?? 1;

  /// Ventas y Abonos comparten la serie de la Caja.
  String _numero(ConfiguracionCaja config, int siguiente) => '${config.serie}-${siguiente.toString().padLeft(4, '0')}';

  // ---------------------------------------------------------------- Abonos

  /// Abono a la cuenta de un Cliente, dentro del Turno abierto, también sin conexión.
  /// Con conexión primero trae el Saldo del servidor y no acepta un Abono mayor; sin conexión, lo que sobra queda
  /// como Saldo a favor.
  Future<Abono> abonar(ClienteCaja cliente, Dinero monto, String metodo) async {
    if (monto.esCero || monto.esNegativo) throw const MontoInvalido();
    if (metodo == Pago.metodoFiado) throw const PagoInvalido('Un Abono no se paga al Fiado.');
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    final enLinea = (await sincronizar()).conectado;
    return _enOrden(() async {
      final turno = await turnoAbierto();
      if (turno == null) throw const SinTurnoAbierto();
      final config = (await configuracion())!;
      if (!config.metodosPago.any((m) => m.nombre == metodo && m.encendido)) {
        throw PagoInvalido('El método $metodo no está encendido.');
      }
      final json = await base.leer(_clientes, cliente.id);
      final actual = json == null ? cliente : ClienteCaja.deJson(json);
      if (enLinea && monto > actual.saldo) throw AbonoMayorQueSaldo(actual.saldo);
      final siguiente = await _siguienteNumero();
      final saldoNuevo = actual.saldo - monto;
      final abono = Abono({
        'id': _uuid.v4(),
        'turnoId': turno.id,
        'clienteId': actual.id,
        'clienteNombre': actual.nombre,
        'monto': monto.quetzales,
        'metodo': metodo,
        'numero': _numero(config, siguiente),
        'saldoAnterior': actual.saldo.quetzales,
        'saldoNuevo': saldoNuevo.quetzales,
        'usuarioId': _quien.id,
        'usuarioNombre': _quien.nombre,
        'fechaHora': _fechaHora(),
      });
      await base.escribir([
        Guardar(_abonos, abono.id, abono.aJson()),
        Guardar(_caja, 'serie', {'siguiente': siguiente + 1}),
        Guardar(_clientes, actual.id, {...actual.aJson(), 'saldo': saldoNuevo.quetzales, 'saldoAl': _ahora().toIso8601String()}),
        ..._encolar('abono', abono.id, abono.aJson()),
      ]);
      _subirEnSegundoPlano();
      return abono;
    });
  }

  /// Los métodos de pago encendidos.
  Future<List<MetodoPago>> metodosDePago() async =>
      [for (final m in (await configuracion())?.metodosPago ?? const <MetodoPago>[]) if (m.encendido) m];

  void _validarPagos(List<Pago> pagos, ConfiguracionCaja config, Dinero total) {
    for (final pago in pagos) {
      final metodo = config.metodosPago.where((m) => m.nombre == pago.metodo && m.encendido).firstOrNull;
      if (metodo == null) throw PagoInvalido('El método ${pago.metodo} no está encendido.');
      if (pago.monto.esNegativo) throw const PagoInvalido('Un pago no puede ser negativo.');
      if (metodo.pideComprobante && (pago.comprobante?.estaVacio ?? true)) throw FaltaComprobante(pago.metodo);
    }
    if (pagos.any((p) => p.metodo == Pago.metodoFiado && !p.monto.esCero)) {
      final cliente = ventaEnCurso.cliente;
      if (cliente == null) throw const FiadoSinCliente();
      if (!cliente.puedeFiar) throw const ClienteNoPuedeFiar();
    }
    final sinVuelto = pagos.where((p) => !p.esEfectivo).fold(Dinero.cero, (s, p) => s + p.monto);
    if (sinVuelto > total) throw const PagoInvalido('Lo que no es efectivo no puede pasar del total: el vuelto sale del efectivo.');
  }

  // ---------------------------------------------------------------- Anulación

  /// Anula la Venta entera con motivo y Autorización del Dueño. Pide conexión: primero sube la cola, para que la
  /// Venta ya esté en el servidor. El servidor revisa que su Turno siga abierto y regresa todo a Existencias.
  Future<Venta> anular(Venta venta, String motivo, Autorizacion autorizacion) async {
    if (motivo.trim().isEmpty) throw const FaltaMotivoDeAnulacion();
    if (!(await sincronizar()).conectado) throw const SinConexion();
    final respuesta = await api.post('/ventas/${venta.id}/anular', {
      'motivo': motivo.trim(),
      'autorizadoPor': autorizacion.duenoId,
    }) as Map<String, Object?>;
    final anulada = Venta({
      ...venta.aJson(),
      'estado': 'anulada',
      'anulacion': respuesta['anulacion'],
      'pendientesFel': respuesta['pendientesFel'] ?? const [],
    });
    await _enOrden(() async {
      if (await base.leer(_ventas, venta.id) != null) await base.escribir([Guardar(_ventas, venta.id, anulada.aJson())]);
    });
    await sincronizar();
    return anulada;
  }

  // ---------------------------------------------------------------- Devolución

  /// Devolución por línea y Cantidad, con Autorización del Dueño y conexión. El dinero sale por [metodo] (el mismo
  /// de la Venta o efectivo) del Turno abierto de esta Caja, aunque la Venta sea de otro Turno u otra Caja.
  Future<Devolucion> devolver(Venta venta, List<LineaADevolver> lineas, String metodo, Autorizacion autorizacion,
      {bool aSaldoAFavor = false}) async {
    final turno = await turnoAbierto();
    if (turno == null) throw const SinTurnoAbierto();
    if (!(await sincronizar()).conectado) throw const SinConexion();
    final respuesta = await api.post('/ventas/${venta.id}/devoluciones', {
      'turnoId': turno.id,
      'metodo': metodo,
      'autorizadoPor': autorizacion.duenoId,
      'lineas': [for (final l in lineas) l.aJson()],
      if (aSaldoAFavor) 'aSaldoAFavor': true,
    }) as Map<String, Object?>;
    final devolucion = Devolucion(respuesta);
    await _enOrden(() => base.escribir([Guardar(_devoluciones, devolucion.id, devolucion.aJson())]));
    // Si bajó el Saldo de un Cliente, la bajada trae el Saldo nuevo.
    await sincronizar();
    return devolucion;
  }

  /// El Cliente de la Venta, si es uno registrado que esta Caja conoce.
  Future<ClienteCaja?> clienteDeVenta(Venta venta) async {
    final id = venta.aJson()['clienteId'] as String?;
    final json = id == null ? null : await base.leer(_clientes, id);
    return json == null ? null : ClienteCaja.deJson(json);
  }

  /// La Venta tiene más días que el parámetro del Negocio: se avisa, sin bloquear.
  Future<bool> devolucionTardia(Venta venta) async {
    final dias = (await configuracion())?.diasAvisoDevolucion ?? 30;
    return _ahora().difference(venta.fechaHora) > Duration(days: dias);
  }

  /// El Turno se abrió un día anterior (en Guatemala): la Caja propone hacer el corte, sin dejar de vender.
  Future<bool> turnoDesdeAyer() async {
    final turno = await turnoAbierto();
    if (turno == null) return false;
    DateTime dia(DateTime t) {
      final g = t.toUtc().subtract(const Duration(hours: 6));
      return DateTime.utc(g.year, g.month, g.day);
    }

    return dia(turno.abiertoEn).isBefore(dia(_ahora()));
  }

  /// Las Ventas del Turno abierto de esta Caja, de la más reciente a la más vieja.
  Future<List<Venta>> ventasDelTurno() async {
    final turno = await turnoAbierto();
    if (turno == null) return const [];
    return [for (final v in await base.todos(_ventas)) if (v['turnoId'] == turno.id) Venta(v)].reversed.toList();
  }

  Map<String, Object?> _lineaJson(LineaEnCurso l, Regimen regimen) {
    final total = l.total;
    final desglose = Precio.desglose(total, regimen);
    return {
      'productoId': l.producto.id,
      'presentacionId': l.forma.presentacion?.id,
      'descripcion': l.descripcion,
      'cantidad': l.cantidad.valor,
      'unidad': l.unidad.codigo,
      'nota': l.nota,
      'precioLista': l.precio.quetzales,
      'precioCobrado': (l.precioCobrado ?? l.precio).quetzales,
      'descuento': l.descuento.quetzales,
      'total': total.quetzales,
      'gravable': desglose?.gravable.quetzales,
      'iva': desglose?.iva.quetzales,
      'costo': null,
      'autorizadoPor': l.autorizadoPor,
    };
  }

  /// El gravable y el IVA de la Venta son la suma de los de sus líneas (Régimen General).
  Map<String, Object?> _totalesDeImpuesto(List<Map<String, Object?>> lineas, Regimen regimen) {
    if (regimen == Regimen.pequenoContribuyente) return {'gravable': null, 'iva': null};
    Dinero sumar(String campo) => lineas.fold(Dinero.cero, (s, l) => s + Dinero.deQuetzales(l[campo] as num));
    return {'gravable': sumar('gravable').quetzales, 'iva': sumar('iva').quetzales};
  }

  /// El efectivo queda con el monto aplicado (lo recibido menos el vuelto) y conserva lo recibido.
  List<Pago> _aplicarVuelto(List<Pago> pagos, Dinero vuelto) {
    var restante = vuelto;
    return [
      for (final p in pagos)
        if (p.esEfectivo && !restante.esCero)
          () {
            final quitar = restante < p.monto ? restante : p.monto;
            restante -= quitar;
            return p.conMonto(p.monto - quitar);
          }()
        else
          p,
    ];
  }

  // ---------------------------------------------------------------- Cola de sincronización

  static const marcaComprobantePendiente = 'comprobante pendiente';

  /// Prepara una operación para subir: las fotos de Comprobante viajan en base64; si se perdió una,
  /// la Venta sube marcada "comprobante pendiente".
  Future<Map<String, Object?>> _paraSubir(Map<String, Object?> operacion) async {
    if (operacion['tipo'] != 'venta') return operacion;
    final venta = Map<String, Object?>.of(operacion['datos'] as Map<String, Object?>);
    var pendiente = false;
    final pagos = <Object?>[];
    for (final p in (venta['pagos'] as List<Object?>).cast<Map<String, Object?>>()) {
      final comprobante = p['comprobante'] as Map<String, Object?>?;
      final ruta = comprobante?['foto'] as String?;
      if (ruta == null) {
        pagos.add(p);
        continue;
      }
      final bytes = await fotos.leer(ruta);
      pendiente |= bytes == null;
      pagos.add({
        ...p,
        'comprobante': {...comprobante!, 'foto': bytes == null ? null : base64Encode(bytes)},
      });
    }
    venta['pagos'] = pagos;
    if (pendiente) venta['marcas'] = {...(venta['marcas'] as List<Object?>).cast<String>(), marcaComprobantePendiente}.toList();
    return {...operacion, 'datos': venta};
  }

  List<Escritura> _encolar(String tipo, String id, Map<String, Object?> datos) => [
        Guardar(_cola, id, {'id': id, 'tipo': tipo, 'datos': datos}),
      ];

  /// Fecha y hora de Guatemala con su desfase: 2026-12-15T09:30:00-06:00.
  String _fechaHora() {
    final local = _ahora().toUtc().subtract(const Duration(hours: 6));
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${dos(local.month)}-${dos(local.day)}T${dos(local.hour)}:${dos(local.minute)}:${dos(local.second)}-06:00';
  }
}

/// Sin almacén de fotos: ningún Comprobante lleva foto.
class _SinFotos implements AlmacenFotos {
  @override
  Future<String> guardar(Uint8List bytes) => throw UnsupportedError('Esta Caja no guarda fotos');

  @override
  Future<Uint8List?> leer(String ruta) async => null;
}
