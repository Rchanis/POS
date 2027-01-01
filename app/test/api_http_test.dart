import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_http.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';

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

  final encargo = Encargo(
    id: 'e1',
    clienteId: 'c1',
    nota: 'Color claro',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      LineaDeEncargo(
        id: 'l1',
        descripcion: 'Silla',
        cantidad: Decimal.parse('2.5'),
        precio: Decimal.parse('342.50'),
        enlace: 'https://ejemplo.com',
      ),
    ],
  );
  const datos = {
    'clienteId': 'c1',
    'nota': 'Color claro',
    'anotadoEn': '2027-01-09T15:00:00.000Z',
    'lineas': [
      {
        'id': 'l1',
        'productoId': null,
        'descripcion': 'Silla',
        'cantidad': '2.5',
        'precio': '342.5',
        'costoEstimado': null,
        'enlace': 'https://ejemplo.com',
        'fotoId': null,
      },
    ],
  };

  test('anota un Encargo y lee el que responde el servidor', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2027-01-09T15:00:00Z",'
      '"lineas":[{"id":"l1","productoId":null,"descripcion":"Silla","cantidad":"2.500",'
      '"precio":"350.50","costoEstimado":"285.00","enlace":null,"fotoId":"f1","estado":"tienda",'
      '"cambios":[{"usuario":"Ana","en":"2027-01-09T16:00:00.123Z","antes":"342.50","despues":"350.50"}]}]}',
      (p) => pedido = p,
    );

    final leido = await api.anotarEncargo(cajero, encargo);

    expect(
      (pedido.method, pedido.url.path),
      ('PUT', '/negocios/n1/encargos/e1'),
    );
    expect(jsonDecode(pedido.body), datos);
    final linea = leido.lineas.single;
    expect('${linea.cantidad}', '2.5');
    expect(linea.estado, EstadoDeLinea.tienda);
    expect(linea.costoEstimado, Decimal.parse('285'));
    expect(linea.cambios.single.usuario, 'Ana');
  });

  test('marca Llegó en una línea y lee el Encargo que responde', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2027-01-09T15:00:00Z",'
      '"lineas":[{"id":"l1","descripcion":"Silla","cantidad":"1","precio":"1","estado":"tienda"}]}',
      (p) => pedido = p,
    );

    final leido = await api.marcarLlego(cajero, 'e1', 'l1');

    expect(
      (pedido.method, pedido.url.path, pedido.body),
      ('PUT', '/negocios/n1/encargos/e1/lineas/l1/llego', ''),
    );
    expect(leido.lineas.single.estado, EstadoDeLinea.tienda);
  });

  test('sube lo pendiente por la cola, a nombre de quien lo hizo', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '[{"id":"e1","rechazo":"cliente_desconocido"}]',
      (p) => pedido = p,
    );

    final rechazo = await api.subirOperacion(
      OperacionPendiente(
        id: 'e1',
        usuario: cajero,
        tipo: 'encargo',
        datos: encargo.datos(),
      ),
    );

    expect(rechazo, 'cliente_desconocido');
    expect((pedido.method, pedido.url.path), ('POST', '/negocios/n1/cola'));
    expect(pedido.headers['X-Usuario'], 'u2');
    expect(jsonDecode(pedido.body), [
      {'id': 'e1', 'tipo': 'encargo', 'datos': datos},
    ]);
  });

  test('una foto sube tal cual', () async {
    late http.Request pedido;
    final api = conRespuesta(200, '{"id":"f1"}', (p) => pedido = p);

    await api.subirFoto(cajero, 'f1', Uint8List.fromList([0xff, 0xd8]));

    expect((pedido.method, pedido.url.path), ('PUT', '/negocios/n1/fotos/f1'));
    expect(pedido.bodyBytes, [0xff, 0xd8]);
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

  test('lee la Lista de compras, con lo que falta en nulo', () async {
    final datos = await conRespuesta(
      200,
      '{"lineas":[{"encargoId":"e1","lineaId":"l1","productoId":null,'
      '"marca":{"estado":"comprado","cantidad":"2","proveedorId":null,"precio":"285.50"},'
      '"marcaEn":"2026-12-28T15:00:00Z","proveedorId":null,"proveedorEn":null,'
      '"deLaTienda":null,"deLaTiendaEn":null}],'
      '"proveedores":[],"deProductos":[],'
      '"existencias":{"p1":"-2"},"minimos":{"p1":"4.000"}}',
    ).listaDeCompras(dueno);

    final silla = datos.lineas[cosaDeEncargo('e1', 'l1')]!;
    expect(silla.comprada, isTrue);
    expect(silla.marca!.precio, Decimal.parse('285.5'));
    expect(silla.marca!.proveedorId, isNull);
    expect(datos.existencias['p1'], Decimal.parse('-2'));
    expect(datos.minimos['p1'], Decimal.fromInt(4));
  });

  test('manda un cambio de la lista con su hora y el Mínimo', () async {
    final pedidos = <http.Request>[];
    final api = conRespuesta(
      200,
      '{"encargoId":null,"lineaId":null,"productoId":"p1","marca":null,"marcaEn":null,'
      '"proveedorId":null,"proveedorEn":null,'
      '"deLaTienda":{"cantidad":"5","agregado":true},"deLaTiendaEn":"2026-12-28T15:00:00Z"}',
      pedidos.add,
    );

    final linea = await api.cambiarLista(
      dueno,
      'x1',
      CambioDeLista(
        cosa: cosaDeLaTienda('p1'),
        en: DateTime.utc(2026, 12, 28, 15),
        deLaTienda: DeLaTienda(cantidad: Decimal.fromInt(5), agregado: true),
      ),
    );
    await api.ponerMinimo(dueno, 'p1', null);

    expect(linea.deLaTienda!.cantidad, Decimal.fromInt(5));
    expect(pedidos.map((p) => '${p.method} ${p.url.path}'), [
      'PUT /negocios/n1/lista-de-compras/cambios/x1',
      'PUT /negocios/n1/productos/p1/minimo',
    ]);
    expect(jsonDecode(pedidos.first.body), {
      'encargoId': null,
      'lineaId': null,
      'productoId': 'p1',
      'en': '2026-12-28T15:00:00.000Z',
      'marca': null,
      'proveedorId': null,
      'deLaTienda': {'cantidad': '5', 'agregado': true},
    });
    expect(jsonDecode(pedidos.last.body), {'minimo': null});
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
    for (final codigo in [502, 503, 504]) {
      expect(
        conRespuesta(codigo, '').usuarios(),
        throwsA(allOf(isA<SinConexion>(), isNot(isA<FallaDelServidor>()))),
      );
    }
  });

  test('un 500 es una falla del servidor con ese pedido', () {
    expect(conRespuesta(500, '').usuarios(), throwsA(isA<FallaDelServidor>()));
  });

  test('pone y quita un código, y lee los que bajan con cada cosa', () async {
    final pedidos = <http.Request>[];
    final deProducto = conRespuesta(200, '{"codigo":"0012"}', pedidos.add);
    await deProducto.ponerCodigoDeProducto(dueno, 'p1', 'ps', '0012');
    await deProducto.ponerCodigoDeProducto(dueno, 'p1', 'ps', null);
    final encargo = await conRespuesta(
      200,
      '{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2026-12-30T00:00:00Z",'
      '"lineas":[{"id":"l1","descripcion":"Silla","cantidad":"1","precio":"9",'
      '"estado":"pendiente","codigos":[{"proveedorId":"ps","codigo":"0042"}]}]}',
      pedidos.add,
    ).ponerCodigoDeLinea(dueno, 'e1', 'l1', 'ps', '0042');
    final lista = await conRespuesta(
      200,
      '{"lineas":[],"proveedores":[],"deProductos":[],"existencias":{},"minimos":{},'
      '"codigos":{"p1":[{"proveedorId":"ps","codigo":"0012"}]}}',
    ).listaDeCompras(dueno);

    expect(pedidos.map((p) => '${p.method} ${p.url.path} ${p.body}'), [
      'PUT /negocios/n1/productos/p1/codigos/ps {"codigo":"0012"}',
      'PUT /negocios/n1/productos/p1/codigos/ps {"codigo":null}',
      'PUT /negocios/n1/encargos/e1/lineas/l1/codigos/ps {"codigo":"0042"}',
    ]);
    const suyo = CodigoEnProveedor('ps', '0042');
    expect(encargo.lineas.single.codigos, [suyo]);
    expect(encargo.datos()['lineas'], [
      containsPair('codigos', [suyo.aJson()]),
    ]);
    expect(lista.codigos['p1'], [const CodigoEnProveedor('ps', '0012')]);
  });
}
