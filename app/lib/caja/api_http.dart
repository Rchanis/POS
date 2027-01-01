import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException;
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:http/http.dart' as http;

import 'anticipo.dart';
import 'api.dart';
import 'api_inventario_http.dart';
import 'api_ventas_http.dart';
import 'cancelaciones.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';
import 'dinero_del_viaje.dart';
import 'encargo.dart';
import 'lista_de_compras.dart';
import 'precio_confirmado.dart';
import 'viaje.dart';

class ApiHttp
    with
        ApiInventarioHttp,
        ApiDeListaHttp,
        ApiDeViajeHttp,
        ApiDeDineroHttp,
        ApiDeCodigosHttp,
        ApiDeConfirmadosHttp,
        ApiDeVentasHttp,
        ApiDeCancelacionesHttp
    implements Api {
  ApiHttp(this._servidor, {http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  final Uri _servidor;
  final http.Client _cliente;

  /// Con señal débil una foto tarda.
  static const _esperaDeFoto = Duration(seconds: 60);

  @override
  Future<List<Usuario>> usuarios() async => [
    for (final u in await _pedir('GET', '/desarrollo/usuarios') as List)
      Usuario.deJson(u as Map<String, dynamic>),
  ];

  @override
  Future<Configuracion> configuracion(Usuario usuario) async =>
      Configuracion.deJson(
        await delNegocio(usuario, 'GET', 'configuracion')
            as Map<String, dynamic>,
      );

  @override
  Future<List<Producto>> productos(Usuario usuario) async => [
    for (final p in await delNegocio(usuario, 'GET', 'productos') as List)
      Producto.deJson(p as Map<String, dynamic>),
  ];

  @override
  Future<List<Cliente>> clientes(Usuario usuario) async => [
    for (final c in await delNegocio(usuario, 'GET', 'clientes') as List)
      Cliente.deJson(c as Map<String, dynamic>),
  ];

  @override
  Future<Cliente> registrarCliente(
    Usuario usuario,
    Cliente cliente,
    bool aunqueSeRepita,
  ) async => Cliente.deJson(
    await delNegocio(usuario, 'PUT', 'clientes/${cliente.id}', {
      'nombre': cliente.nombre,
      'telefono': cliente.telefono,
      'aunqueSeRepita': aunqueSeRepita,
    }) as Map<String, dynamic>,
  );

  @override
  Future<List<Encargo>> encargos(Usuario usuario) async => [
    for (final e in await delNegocio(usuario, 'GET', 'encargos') as List)
      Encargo.deJson(e as Map<String, dynamic>),
  ];

  @override
  Future<Encargo> anotarEncargo(Usuario usuario, Encargo encargo) async =>
      Encargo.deJson(
        await delNegocio(
          usuario,
          'PUT',
          'encargos/${encargo.id}',
          encargo.datos(),
        ) as Map<String, dynamic>,
      );

  @override
  Future<Encargo> cambiarPrecio(
    Usuario usuario,
    String encargoId,
    String lineaId,
    Decimal precio,
    Decimal antes,
  ) async => Encargo.deJson(
    await delNegocio(
      usuario,
      'PUT',
      'encargos/$encargoId/lineas/$lineaId/precio',
      {'precio': '$precio', 'antes': '$antes'},
    ) as Map<String, dynamic>,
  );

  @override
  Future<Encargo> marcarLlego(
    Usuario usuario,
    String encargoId,
    String lineaId,
  ) async => Encargo.deJson(
    await delNegocio(
      usuario,
      'PUT',
      'encargos/$encargoId/lineas/$lineaId/llego',
    ) as Map<String, dynamic>,
  );

  @override
  Future<void> subirFoto(Usuario usuario, String id, Uint8List foto) =>
      delNegocio(usuario, 'PUT', 'fotos/$id', foto);

  @override
  Future<Uint8List> foto(Usuario usuario, String id) => _enviar(
    'GET',
    '/negocios/${usuario.negocioId}/fotos/$id',
    usuario: usuario,
    espera: _esperaDeFoto,
  );

  @override
  Future<Decimal> porcentajeSugerido(Usuario usuario) async {
    final json = await delNegocio(
      usuario,
      'GET',
      'porcentaje-sugerido',
    ) as Map<String, dynamic>;
    return Decimal.parse(json['porcentaje'] as String);
  }

  @override
  Future<void> cambiarPorcentaje(Usuario usuario, Decimal porcentaje) =>
      delNegocio(usuario, 'PUT', 'porcentaje-sugerido', {
        'porcentaje': '$porcentaje',
      });

  @override
  Future<CajaRegistrada> registrarCaja(Usuario usuario, String id) async =>
      CajaRegistrada.deJson(
        await delNegocio(usuario, 'PUT', 'cajas/$id') as Map<String, dynamic>,
      );

  @override
  Future<Set<MetodoDePago>> pedirComprobante(
    Usuario usuario,
    MetodoDePago metodo,
    bool pedir,
  ) async => {
    for (final m in await delNegocio(
      usuario,
      'PUT',
      'metodos-de-pago/${metodo.name}',
      {'pideComprobante': pedir},
    ) as List)
      MetodoDePago.values.byName(m as String),
  };

  @override
  Future<Encargo> recibirAnticipo(OperacionPendiente anticipo) async =>
      Encargo.deJson(
        await delNegocio(
          anticipo.usuario,
          'PUT',
          'anticipos/${anticipo.id}',
          anticipo.datos,
        ) as Map<String, dynamic>,
      );

  @override
  Future<String?> subirOperacion(OperacionPendiente operacion) async {
    final respuestas = await delNegocio(operacion.usuario, 'POST', 'cola', [
      {'id': operacion.id, 'tipo': operacion.tipo, 'datos': operacion.datos},
    ]) as List;
    return (respuestas.single as Map<String, dynamic>)['rechazo'] as String?;
  }

  @override
  Future<List<EstadoFuncion>> funciones(Usuario usuario) async =>
      _estados(await delNegocio(usuario, 'GET', 'funciones'));

  @override
  Future<List<EstadoFuncion>> cambiarFuncion(
    Usuario usuario,
    Funcion funcion,
    bool encendida,
  ) async => _estados(
    await delNegocio(usuario, 'PUT', 'funciones', {
      'funcion': funcion.name,
      'encendida': encendida,
    }),
  );

  List<EstadoFuncion> _estados(Object? json) => [
    for (final e in json as List)
      EstadoFuncion.deJson(e as Map<String, dynamic>),
  ];

  @override
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]) => _pedir(metodo, '/negocios/${usuario.negocioId}/$ruta', usuario, cuerpo);

  Future<Object?> _pedir(
    String metodo,
    String ruta, [
    Usuario? usuario,
    Object? cuerpo,
  ]) async {
    final respuesta = await _enviar(
      metodo,
      ruta,
      usuario: usuario,
      cuerpo: cuerpo,
      espera: cuerpo is Uint8List ? _esperaDeFoto : const Duration(seconds: 10),
    );
    try {
      return jsonDecode(utf8.decode(respuesta));
    } on FormatException {
      // No contestó el servidor sino la red, como un wifi que pide entrar.
      throw const SinConexion();
    }
  }

  /// Un [Uint8List] va tal cual; lo demás, como JSON.
  Future<Uint8List> _enviar(
    String metodo,
    String ruta, {
    required Duration espera,
    Usuario? usuario,
    Object? cuerpo,
  }) async {
    final pedido = http.Request(metodo, _servidor.resolve(ruta));
    if (usuario != null) pedido.headers['X-Usuario'] = usuario.id;
    if (cuerpo is Uint8List) {
      pedido.headers['Content-Type'] = 'application/octet-stream';
      pedido.bodyBytes = cuerpo;
    } else if (cuerpo != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(cuerpo);
    }

    final http.Response respuesta;
    try {
      respuesta = await _cliente
          .send(pedido)
          .then(http.Response.fromStream)
          .timeout(espera);
    } on http.ClientException {
      throw const SinConexion();
    } on IOException {
      throw const SinConexion(); // la conexión segura no se pudo abrir
    } on TimeoutException {
      throw const SinConexion();
    }
    // Estos los contesta quien está delante del servidor cuando no lo alcanza.
    if (const {502, 503, 504}.contains(respuesta.statusCode)) {
      throw const SinConexion();
    }
    if (respuesta.statusCode >= 500) throw const FallaDelServidor();
    if (respuesta.statusCode >= 400) {
      throw Rechazo(
        _codigo(utf8.decode(respuesta.bodyBytes, allowMalformed: true)),
      );
    }
    return respuesta.bodyBytes;
  }

  String _codigo(String cuerpo) {
    try {
      return (jsonDecode(cuerpo) as Map<String, dynamic>)['codigo'] as String;
    } on Object {
      return 'desconocido';
    }
  }
}
