import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api.dart';
import 'api_inventario_http.dart';

class ApiHttp with ApiInventarioHttp implements Api {
  ApiHttp(this._servidor, {http.Client? cliente})
    : _cliente = cliente ?? http.Client();

  final Uri _servidor;
  final http.Client _cliente;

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
    final pedido = http.Request(metodo, _servidor.resolve(ruta));
    if (usuario != null) pedido.headers['X-Usuario'] = usuario.id;
    if (cuerpo != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(cuerpo);
    }

    final http.Response respuesta;
    try {
      respuesta = await _cliente
          .send(pedido)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
    } on http.ClientException {
      throw const SinConexion();
    } on TimeoutException {
      throw const SinConexion();
    }
    if (respuesta.statusCode >= 500) throw const SinConexion();
    final texto = utf8.decode(respuesta.bodyBytes);
    if (respuesta.statusCode >= 400) throw Rechazo(_codigo(texto));
    return jsonDecode(texto);
  }

  String _codigo(String cuerpo) {
    try {
      return (jsonDecode(cuerpo) as Map<String, dynamic>)['codigo'] as String;
    } on Object {
      return 'desconocido';
    }
  }
}
