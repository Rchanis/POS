import 'package:pos/api/api_pos.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';

/// API falsa para probar el motor de la Caja: un servidor mínimo en memoria que puede estar "sin conexión".
///
/// Imita los contratos de la API (bajada desde una marca, subida idempotente por UUID) sin reglas del servidor:
/// esas se prueban en el servidor.
class ApiFalsa implements ApiPos {
  ApiFalsa({this.nombreNegocio = 'Ferretería El Clavo'});

  String nombreNegocio;
  String regimen = 'General';
  Map<String, Object?>? datosFiscales;
  List<Map<String, Object?>> metodosPago = [
    {'nombre': 'Efectivo', 'encendido': true, 'pideComprobante': false},
    {'nombre': 'Tarjeta', 'encendido': true, 'pideComprobante': false},
    {'nombre': 'Transferencia', 'encendido': true, 'pideComprobante': false},
  ];
  bool conectada = true;

  /// El Diseño de la Caja y las Categorías del Negocio, como los dejó el Dueño.
  Map<String, Object?>? diseno;
  List<Map<String, Object?>> categorias = [];

  /// Los Usuarios con PIN que bajan a la Caja, con su PIN en claro solo aquí, para verificar el primer inicio.
  List<Map<String, Object?>> usuarios = [];
  int entradas = 0;
  bool altaRapidaAlVender = false;
  bool limiteFiadoBloquea = false;
  bool guiaPendiente = false;

  /// El estado de pago del Negocio como lo manda el servidor ("Normal", "Gracia", "SoloConsulta").
  String estadoDePago = 'Normal';
  int? diasParaSoloConsulta;

  /// Los dispositivos que se registraron para el Resumen diario.
  final registrosPush = <Map<String, Object?>>[];

  /// El Dueño dio de baja este dispositivo: sube, pero al bajar recibe la orden de borrar sus datos.
  bool dadoDeBaja = false;

  /// La última bajada que pidió la Caja, con su marca y lo que le quedaba sin subir.
  Uri? ultimaBajada;
  List<Map<String, Object?>> clientes = [];
  final pinesCambiados = <String, String>{};

  /// Si se pone, la siguiente subida guarda las operaciones pero falla antes de responder (subida a medias).
  bool fallarAlResponderSubida = false;

  final dispositivo = const DispositivoApi(
    id: 'disp-1',
    negocioId: 'neg-1',
    tipo: 'Caja',
    nombre: 'Caja 1',
    serie: 'C1',
    token: 'token-caja',
  );

  final _productos = <String, ({int marca, Map<String, Object?> json})>{};
  int _marca = 0;

  /// Las operaciones que llegaron al servidor, por UUID, en orden de llegada.
  final recibidas = <String, Map<String, Object?>>{};
  final anulaciones = <Map<String, Object?>>[];
  final devoluciones = <Map<String, Object?>>[];

  /// Ventas ya facturadas fuera del POS: qué pendiente de FEL deja anularlas o devolverlas.
  final facturadas = <String, String>{};
  final aCuentaDevuelto = <String, num>{};
  final turnosCortados = <String>{};
  int subidas = 0;

  /// Cuántas veces llegó cada operación, para ver que no se sube dos veces a la vez.
  final vecesRecibida = <String, int>{};

  /// Agrega o cambia un Producto en el servidor, como lo haría el Dueño.
  void guardarProducto(Map<String, Object?> producto) =>
      _productos[producto['id'] as String] = (marca: ++_marca, json: producto);

  @override
  void usarSesion(SesionApi? sesion) => sesionEnUso = sesion;

  /// La sesión con la que la app haría las llamadas que piden conexión.
  SesionApi? sesionEnUso;

  @override
  void usarDispositivo(DispositivoApi? dispositivo) {}

  @override
  Future<SesionApi> iniciarSesion(String correo, String contrasena, {String? instalacion}) => throw UnimplementedError();

  @override
  Future<Object?> sinSesion(String ruta, Object? cuerpo) => throw UnimplementedError(ruta);

  @override
  Future<Object?> get(String ruta) async {
    _revisarConexion();
    throw UnimplementedError(ruta);
  }

  @override
  Future<List<int>> descargar(String ruta, {Object? cuerpo}) async {
    _revisarConexion();
    return const [];
  }

  @override
  Future<Object?> post(String ruta, Object? cuerpo) async {
    _revisarConexion();
    if (RegExp(r'^/ventas/([^/]+)/devoluciones$').firstMatch(ruta) case final m?) {
      final subida = recibidas[m.group(1)];
      if (subida == null) throw const ErrorApi(404, 'no_encontrado', 'No se encontró la Venta.');
      final venta = subida['datos'] as Map<String, Object?>;
      final pedido = cuerpo as Map<String, Object?>;
      devoluciones.add({'ventaId': m.group(1), ...pedido});
      final lineasVenta = (venta['lineas'] as List<Object?>).cast<Map<String, Object?>>();
      final lineas = [
        for (final l in (pedido['lineas'] as List<Object?>).cast<Map<String, Object?>>())
          () {
            final vendida = lineasVenta[l['indice'] as int];
            final monto = (vendida['total'] as num) * (l['cantidad'] as num) / (vendida['cantidad'] as num);
            return {
              'indice': l['indice'], 'descripcion': vendida['descripcion'], 'cantidad': l['cantidad'],
              'unidad': vendida['unidad'], 'monto': (monto * 100).round() / 100, 'destino': l['destino'],
            };
          }(),
      ];
      final total = lineas.fold<num>(0, (s, l) => s + (l['monto'] as num));
      // Como el servidor: primero se resta lo fiado que queda pendiente.
      final fiado = (venta['pagos'] as List<Object?>).cast<Map<String, Object?>>()
          .where((p) => p['metodo'] == 'Fiado').fold<num>(0, (s, p) => s + (p['monto'] as num));
      final yaACuenta = aCuentaDevuelto[m.group(1)] ?? 0;
      final aCuenta = pedido['aSaldoAFavor'] == true ? total : (total < fiado - yaACuenta ? total : fiado - yaACuenta);
      aCuentaDevuelto[m.group(1)!] = yaACuenta + aCuenta;
      return {
        'id': 'd-${devoluciones.length}', 'ventaId': m.group(1), 'ventaNumero': venta['numero'], 'turnoId': pedido['turnoId'],
        'lineas': lineas, 'monto': total, 'aCuenta': aCuenta, 'dinero': total - aCuenta, 'metodo': pedido['metodo'],
        'fecha': '2026-12-16T18:00:00Z',
        'pendienteFel': ?facturadas[m.group(1)],
      };
    }
    if (RegExp(r'^/ventas/([^/]+)/anular$').firstMatch(ruta) case final m?) {
      final subida = recibidas[m.group(1)];
      if (subida == null) throw const ErrorApi(404, 'no_encontrado', 'No se encontró la Venta.');
      if (turnosCortados.contains((subida['datos'] as Map<String, Object?>)['turnoId'])) {
        throw const ErrorApi(409, 'turno_cerrado', 'El Turno de la Venta ya tiene su Corte de caja.');
      }
      anulaciones.add({'ventaId': m.group(1), ...cuerpo as Map<String, Object?>});
      return {
        ...subida['datos'] as Map<String, Object?>,
        'estado': 'anulada',
        'pendientesFel': [
          if (facturadas[m.group(1)] case final pendiente?) {'id': 'p-1', 'tipo': pendiente, 'fecha': '2026-12-16T18:00:00Z'},
        ],
      };
    }
    if (ruta == '/notificaciones/registro') {
      registrosPush.add(cuerpo as Map<String, Object?>);
      return null;
    }
    if (ruta == '/clientes') {
      final pedido = cuerpo as Map<String, Object?>;
      final telefono = (pedido['telefono'] as String).replaceAll(RegExp(r'\D'), '');
      final repetido = clientes.where((c) => c['telefono'] == telefono).firstOrNull;
      if (repetido != null && pedido['crearAunqueSeRepita'] != true) {
        throw ErrorApi(409, 'telefono_repetido', 'Ya existe un Cliente con este teléfono. ¿Es el mismo?', datos: {'cliente': repetido});
      }
      final cliente = {
        'id': 'c-${clientes.length + 1}',
        'nombre': pedido['nombre'],
        'telefono': telefono,
        'nitCui': pedido['nitCui'],
        'nota': pedido['nota'],
        'puedeFiar': false,
      };
      clientes.add(cliente);
      return cliente;
    }
    throw UnimplementedError(ruta);
  }

  @override
  Future<Object?> put(String ruta, Object? cuerpo) async {
    _revisarConexion();
    throw UnimplementedError(ruta);
  }

  @override
  Future<Object?> delete(String ruta) async {
    _revisarConexion();
    throw UnimplementedError(ruta);
  }

  @override
  Future<Object?> getCaja(String ruta) async {
    _revisarConexion();
    final uri = Uri.parse(ruta);
    if (uri.path == '/bajada') {
      ultimaBajada = uri;
      if (dadoDeBaja) throw const ErrorApi(410, 'dado_de_baja', 'Este dispositivo fue dado de baja.');
      final desde = int.parse(uri.queryParameters['marca'] ?? '0');
      final cambios = _productos.values.where((p) => p.marca > desde).toList()..sort((a, b) => a.marca - b.marca);
      return {
        'marca': cambios.isEmpty ? desde : cambios.last.marca,
        'negocio': {'id': dispositivo.negocioId, 'nombre': nombreNegocio, 'regimen': regimen, 'datosFiscales': datosFiscales, 'metodosPago': metodosPago, 'altaRapidaAlVender': altaRapidaAlVender, 'limiteFiadoBloquea': limiteFiadoBloquea, 'guiaPendiente': guiaPendiente, 'estadoDePago': estadoDePago, 'diasParaSoloConsulta': diasParaSoloConsulta},
        'dispositivo': {
          'id': dispositivo.id,
          'tipo': dispositivo.tipo,
          'nombre': dispositivo.nombre,
          'serie': dispositivo.serie,
          'diseno': diseno,
        },
        'productos': [for (final c in cambios) c.json],
        'unidades': <Object?>[],
        'categorias': categorias,
        'usuarios': usuarios,
        'clientes': clientes,
      };
    }
    throw UnimplementedError(ruta);
  }

  @override
  Future<Object?> postCaja(String ruta, Object? cuerpo) async {
    _revisarConexion();
    if (ruta == '/entrar') {
      entradas++;
      final pedido = cuerpo as Map<String, Object?>;
      final usuario = usuarios.where((u) => u['id'] == pedido['usuarioId']).firstOrNull;
      if (usuario == null || !Pin.verificar(pedido['pin'] as String, usuario['hashPin'] as String?)) {
        throw const ErrorApi(401, 'pin_incorrecto', 'El PIN no es correcto.');
      }
      return {'id': usuario['id'], 'nombre': usuario['nombre'], 'rol': usuario['rol'], 'token': 'token-${usuario['id']}-$entradas'};
    }
    if (ruta == '/subida') {
      subidas++;
      final operaciones = (cuerpo as Map<String, Object?>)['operaciones'] as List<Object?>;
      final aceptadas = <String>[];
      for (final o in operaciones.cast<Map<String, Object?>>()) {
        recibidas.putIfAbsent(o['id'] as String, () => o);
        vecesRecibida.update(o['id'] as String, (n) => n + 1, ifAbsent: () => 1);
        aceptadas.add(o['id'] as String);
      }
      if (fallarAlResponderSubida) {
        fallarAlResponderSubida = false;
        throw const SinConexion();
      }
      return {'aceptadas': aceptadas, 'rechazadas': <Object?>[], 'avisos': <Object?>[]};
    }
    throw UnimplementedError(ruta);
  }

  @override
  Future<Object?> putCaja(String ruta, Object? cuerpo) async {
    _revisarConexion();
    final cambio = RegExp(r'^/usuarios/([^/]+)/pin$').firstMatch(ruta);
    if (cambio != null) {
      final pedido = cuerpo as Map<String, Object?>;
      final usuario = usuarios.firstWhere((u) => u['id'] == cambio[1]);
      if (!Pin.verificar(pedido['pinActual'] as String, usuario['hashPin'] as String?)) {
        throw const ErrorApi(401, 'pin_incorrecto', 'El PIN no es correcto.');
      }
      pinesCambiados[cambio[1]!] = pedido['pinNuevo'] as String;
      usuario['hashPin'] = Pin.hash(pedido['pinNuevo'] as String);
      return null;
    }
    throw UnimplementedError(ruta);
  }

  void _revisarConexion() {
    if (!conectada) throw const SinConexion();
  }
}

/// Productos de ejemplo del dominio, como los manda la API.
Map<String, Object?> productoPorPieza(String id, String nombre, double precio) => {
      'id': id,
      'nombre': nombre,
      'unidadBase': {'codigo': 'pza', 'nombre': 'pieza', 'plural': 'piezas', 'decimales': 0},
      'precio': precio,
    };

const duenoDePrueba = UsuarioCaja(id: 'u-dueno', nombre: 'Don Beto', rol: 'Dueno');
