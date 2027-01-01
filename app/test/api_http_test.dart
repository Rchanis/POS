import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_http.dart';

import 'api_falsa.dart';

/// Las respuestas son las que comprueban las pruebas de la API en server/Pruebas/Api.
void main() {
  ApiHttp conRespuesta(
    int estado,
    String cuerpo, [
    void Function(http.Request)? ver,
  ]) => ApiHttp(
    Uri.parse('http://127.0.0.1:5080'),
    cliente: MockClient((pedido) async {
      ver?.call(pedido);
      return http.Response.bytes(utf8.encode(cuerpo), estado);
    }),
  );

  test('pide la configuración del Negocio a nombre del Usuario', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"negocio":"Tienda Ñandú","funciones":["compras","codigosDelProveedor"]}',
      (p) => pedido = p,
    );

    final configuracion = await api.configuracion(dueno);

    expect(pedido.url.path, '/negocios/n1/configuracion');
    expect(pedido.headers['X-Usuario'], 'u1');
    expect(configuracion.negocio, 'Tienda Ñandú');
    expect(configuracion.funciones, {
      Funcion.compras,
      Funcion.codigosDelProveedor,
    });
  });

  test('lee el catálogo con el precio exacto', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '[{"id":"p1","nombre":"Café","precio":"1234.10"}]',
      (p) => pedido = p,
    );

    final productos = await api.productos(cajero);

    expect(pedido.url.path, '/negocios/n1/productos');
    expect(productos.single.precio, Decimal.parse('1234.10'));
  });

  test('cambia una Función y lee el motivo que impide apagarla', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '[{"funcion":"encargos","encendida":true,'
      '"motivo":{"codigo":"encargos_abiertos","cantidad":3}}]',
      (p) => pedido = p,
    );

    final estados = await api.cambiarFuncion(dueno, Funcion.encargos, true);

    expect(pedido.method, 'PUT');
    expect(jsonDecode(pedido.body), {'funcion': 'encargos', 'encendida': true});
    expect(estados.single.motivo!.codigo, 'encargos_abiertos');
    expect(estados.single.motivo!.cantidad, 3);
  });

  test('un rechazo trae su código', () {
    expect(
      conRespuesta(403, '{"codigo":"solo_dueno"}').funciones(cajero),
      throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', 'solo_dueno')),
    );
    expect(
      conRespuesta(400, '').funciones(cajero),
      throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', 'desconocido')),
    );
  });

  test('sin red o con el servidor caído es sin conexión', () {
    final sinRed = ApiHttp(
      Uri.parse('http://127.0.0.1:5080'),
      cliente: MockClient((_) async => throw http.ClientException('sin red')),
    );
    expect(sinRed.usuarios(), throwsA(isA<SinConexion>()));
    expect(conRespuesta(503, '').usuarios(), throwsA(isA<SinConexion>()));
  });
}
