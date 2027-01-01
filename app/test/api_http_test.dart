import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_http.dart';
import 'package:pos/caja/api_inventario.dart';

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

  test('registra una Entrada con decimales como texto y la lee', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"id":"e1","fecha":"2026-12-28","deQuien":"Mayoreo","nota":"",'
      '"lineas":[{"productoId":"p1","cantidad":"1.125","costo":"48.50"}]}',
      (p) => pedido = p,
    );

    final guardada = await api.registrarEntrada(
      dueno,
      Entrada(
        id: 'e1',
        fecha: DateTime(2026, 12, 28, 23),
        deQuien: '',
        nota: '',
        lineas: [
          LineaDeEntrada(
            productoId: 'p1',
            cantidad: Decimal.parse('1.125'),
            costo: Decimal.parse('48.50'),
          ),
        ],
      ),
      proveedorId: 'ps',
    );

    expect((pedido.method, pedido.url.path), ('POST', '/negocios/n1/entradas'));
    expect(jsonDecode(pedido.body), {
      'id': 'e1',
      'fecha': '2026-12-28',
      'deQuien': '',
      'nota': '',
      'proveedorId': 'ps',
      'lineas': [
        {'productoId': 'p1', 'cantidad': '1.125', 'costo': '48.5'},
      ],
    });
    expect(guardada.fecha, DateTime(2026, 12, 28));
    expect(guardada.lineas.single.costo, Decimal.parse('48.50'));
  });

  test('lee los Proveedores de un Producto, con o sin último precio', () async {
    final api = conRespuesta(
      200,
      '[{"productoId":"p1","proveedorId":"ps","habitual":true,'
      '"ultimoPrecio":"66.95","ultimoPrecioFecha":"2026-12-28"},'
      '{"productoId":"p1","proveedorId":"pb","habitual":false,'
      '"ultimoPrecio":null,"ultimoPrecioFecha":null}]',
    );

    final [socio, empresas] = await api.proveedoresDeProductos(dueno);

    expect(socio.habitual, isTrue);
    expect(socio.ultimoPrecio, Decimal.parse('66.95'));
    expect(socio.ultimoPrecioFecha, DateTime(2026, 12, 28));
    expect(empresas.ultimoPrecio, isNull);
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
