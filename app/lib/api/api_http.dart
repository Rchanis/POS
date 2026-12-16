import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_pos.dart';

/// La API propia por HTTP.
class ApiHttp implements ApiPos {
  ApiHttp(this.base, {http.Client? cliente}) : _cliente = cliente ?? http.Client();

  /// Por ejemplo http://10.0.2.2:5137 desde el emulador de Android.
  final Uri base;
  final http.Client _cliente;
  SesionApi? _sesion;
  DispositivoApi? _dispositivo;

  static const _espera = Duration(seconds: 15);

  @override
  void usarSesion(SesionApi? sesion) => _sesion = sesion;

  @override
  void usarDispositivo(DispositivoApi? dispositivo) => _dispositivo = dispositivo;

  @override
  Future<Object?> getCaja(String ruta) => _enviar('GET', _deLaCaja(ruta), null, token: _dispositivo?.token);

  @override
  Future<Object?> postCaja(String ruta, Object? cuerpo) => _enviar('POST', _deLaCaja(ruta), cuerpo, token: _dispositivo?.token);

  @override
  Future<Object?> putCaja(String ruta, Object? cuerpo) => _enviar('PUT', _deLaCaja(ruta), cuerpo, token: _dispositivo?.token);

  String _deLaCaja(String ruta) {
    final dispositivo = _dispositivo;
    if (dispositivo == null) throw const ErrorApi(401, 'no_autenticado', 'El dispositivo no está registrado.');
    return '/negocios/${dispositivo.negocioId}/caja$ruta';
  }

  @override
  Future<SesionApi> iniciarSesion(String correo, String contrasena, {String? instalacion}) async {
    final json = await _enviar('POST', '/sesiones', {'correo': correo, 'contrasena': contrasena, 'instalacion': instalacion});
    return SesionApi.deJson(json as Map<String, Object?>);
  }

  @override
  Future<Object?> sinSesion(String ruta, Object? cuerpo) => _enviar('POST', ruta, cuerpo, token: '');

  @override
  Future<Object?> get(String ruta) => _enviar('GET', _delNegocio(ruta), null);

  @override
  Future<Object?> post(String ruta, Object? cuerpo) => _enviar('POST', _delNegocio(ruta), cuerpo);

  @override
  Future<Object?> put(String ruta, Object? cuerpo) => _enviar('PUT', _delNegocio(ruta), cuerpo);

  @override
  Future<Object?> delete(String ruta) => _enviar('DELETE', _delNegocio(ruta), null);

  @override
  Future<List<int>> descargar(String ruta, {Object? cuerpo}) async {
    final pedido = http.Request(cuerpo == null ? 'GET' : 'POST', base.resolve(_delNegocio(ruta)));
    if (cuerpo != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(cuerpo);
    }
    final token = _sesion?.token;
    if (token != null) pedido.headers['Authorization'] = 'Bearer $token';
    final http.Response respuesta;
    try {
      respuesta = await http.Response.fromStream(await _cliente.send(pedido).timeout(_espera));
    } on SocketException {
      throw const SinConexion();
    } on TimeoutException {
      throw const SinConexion();
    } on http.ClientException {
      throw const SinConexion();
    }
    if (respuesta.statusCode >= 400) {
      final texto = utf8.decode(respuesta.bodyBytes);
      final json = texto.isEmpty ? null : jsonDecode(texto);
      final error = json is Map<String, Object?> ? json : const <String, Object?>{};
      throw ErrorApi(respuesta.statusCode, error['codigo'] as String? ?? 'error', error['mensaje'] as String? ?? texto, datos: error);
    }
    return respuesta.bodyBytes;
  }

  String _delNegocio(String ruta) {
    final sesion = _sesion;
    if (sesion == null) throw const ErrorApi(401, 'no_autenticado', 'Hace falta iniciar sesión.');
    return '/negocios/${sesion.negocioId}$ruta';
  }

  Future<Object?> _enviar(String metodo, String ruta, Object? cuerpo, {String? token}) async {
    final pedido = http.Request(metodo, base.resolve(ruta));
    pedido.headers['Content-Type'] = 'application/json';
    token ??= _sesion?.token;
    if (token != null && token.isNotEmpty) pedido.headers['Authorization'] = 'Bearer $token';
    if (cuerpo != null) pedido.body = jsonEncode(cuerpo);
    final http.Response respuesta;
    try {
      respuesta = await http.Response.fromStream(await _cliente.send(pedido).timeout(_espera));
    } on SocketException {
      throw const SinConexion();
    } on TimeoutException {
      throw const SinConexion();
    } on http.ClientException {
      throw const SinConexion();
    }
    final texto = utf8.decode(respuesta.bodyBytes);
    final json = texto.isEmpty ? null : jsonDecode(texto);
    if (respuesta.statusCode >= 400) {
      final error = json is Map<String, Object?> ? json : const <String, Object?>{};
      throw ErrorApi(respuesta.statusCode, error['codigo'] as String? ?? 'error', error['mensaje'] as String? ?? texto, datos: error);
    }
    return json;
  }
}
