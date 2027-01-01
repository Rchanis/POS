import 'dart:convert';
import 'dart:io' show HandshakeException;
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_http.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/viaje.dart';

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

  test('registra la Caja con el id del dispositivo y lee su serie', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"id":"d1","nombre":"Caja 2","serie":"C2"}',
      (p) => pedido = p,
    );

    final registrada = await api.registrarCaja(dueno, 'd1');

    expect((pedido.method, pedido.url.path), ('PUT', '/negocios/n1/cajas/d1'));
    expect((registrada.nombre, registrada.serie), ('Caja 2', 'C2'));
    expect(registrada.ultimoNumero, 0);
  });

  test('pide Comprobante con un método y lee los que lo piden', () async {
    late http.Request pedido;
    final api = conRespuesta(200, '["transferencia"]', (p) => pedido = p);

    final metodos = await api.pedirComprobante(
      dueno,
      MetodoDePago.transferencia,
      true,
    );

    expect(
      (pedido.method, pedido.url.path),
      ('PUT', '/negocios/n1/metodos-de-pago/transferencia'),
    );
    expect(jsonDecode(pedido.body), {'pideComprobante': true});
    expect(metodos, {MetodoDePago.transferencia});

    final configuracion = await conRespuesta(
      200,
      '{"negocio":"Tienda","funciones":[],"conComprobante":["tarjeta"]}',
    ).configuracion(cajero);
    expect(configuracion.conComprobante, {MetodoDePago.tarjeta});
  });

  test('recibe un Anticipo y lee el Encargo con lo que lleva dejado', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2027-01-09T15:00:00Z",'
      '"lineas":[{"id":"l1","productoId":null,"descripcion":"Silla","cantidad":"1.000",'
      '"precio":"100.01","enlace":null,"fotoId":null,"estado":"pendiente","cambios":[]}],'
      '"anticipos":[{"id":"a1","numero":"C1-0001","monto":"50.01","metodo":"tarjeta","referencia":"77",'
      '"fotoId":null,"usuario":"Luis","recibidoEn":"2027-01-09T16:00:00Z","total":"100.01","dejado":"50.01"}]}',
      (p) => pedido = p,
    );

    final leido = await api.recibirAnticipo(
      OperacionPendiente(
        id: 'a1',
        usuario: cajero,
        tipo: 'anticipo',
        datos: const {'monto': '50.01'},
      ),
    );

    expect(
      (pedido.method, pedido.url.path),
      ('PUT', '/negocios/n1/anticipos/a1'),
    );
    expect(jsonDecode(pedido.body), {'monto': '50.01'});
    expect(leido.falta, Decimal.parse('50'));
    final anticipo = leido.anticipos.single;
    expect(
      (anticipo.numero, anticipo.metodo, anticipo.referencia),
      ('C1-0001', MetodoDePago.tarjeta, '77'),
    );
    expect(anticipo.usuario, 'Luis');
  });

  test('entrega y lee cómo quedaron el Encargo y su Cliente', () async {
    late http.Request pedido;
    final api = conRespuesta(
      200,
      '{"encargo":{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2027-01-09T15:00:00Z",'
      '"lineas":[{"id":"l1","productoId":null,"descripcion":"Silla","cantidad":"1","precio":"150.50",'
      '"enlace":null,"fotoId":null,"costoEstimado":null,"estado":"entregado","cambios":[]}],"anticipos":[],'
      '"ventas":[{"id":"v1","numero":"C1-0002","usuario":"Luis","vendidaEn":"2027-01-09T16:00:00Z",'
      '"lineas":[{"id":"l1","descripcion":"Silla","cantidad":"1","precio":"150.50","repetida":false}],'
      '"pagos":[{"forma":"efectivo","monto":"100.50","recibido":"200","referencia":null,"fotoId":null},'
      '{"forma":"fiado","monto":"50","recibido":null,"referencia":null,"fotoId":null}],'
      '"total":"150.50","anticipoUsado":"0","saldoNuevo":"50"}],'
      '"devueltos":[{"id":"d1","monto":"5","metodo":"efectivo","usuario":"Luis","devueltoEn":"2027-01-09T16:00:00Z"}]},'
      '"cliente":{"id":"c1","nombre":"Marta","telefono":"5555-0101","puedeFiar":true,"limite":"300",'
      '"saldo":"50","saldoEn":"2027-01-09T16:00:01Z"}}',
      (p) => pedido = p,
    );

    final (encargo, cliente) = await api.entregar(
      OperacionPendiente(
        id: 'v1',
        usuario: cajero,
        tipo: 'venta',
        datos: const {'numero': 'C1-0002'},
      ),
    );

    expect((pedido.method, pedido.url.path), ('PUT', '/negocios/n1/ventas/v1'));
    expect(jsonDecode(pedido.body), {'numero': 'C1-0002'});
    final venta = encargo.ventas.single;
    expect(
      (venta.numero, '${venta.total}', '${venta.vuelto}'),
      ('C1-0002', '150.5', '99.5'),
    );
    expect('${encargo.devueltos.single.monto}', '5');
    expect(
      (cliente.puedeFiar, '${cliente.limite}', '${cliente.saldo}'),
      (true, '300', '50'),
    );
    expect(cliente.saldoEn, DateTime.utc(2027, 1, 9, 16, 0, 1));
  });

  test('devuelve un Anticipo y cambia el Fiado por sus rutas', () async {
    final pedidos = <http.Request>[];
    final devuelto =
        await conRespuesta(
          200,
          '{"id":"e1","clienteId":"c1","nota":null,"anotadoEn":"2027-01-09T15:00:00Z","lineas":[],'
          '"anticipos":[],"ventas":[],"devueltos":[]}',
          pedidos.add,
        ).devolverAnticipo(
          OperacionPendiente(
            id: 'd1',
            usuario: cajero,
            tipo: 'devolucion_de_anticipo',
            datos: const {'monto': '5'},
          ),
        );
    await conRespuesta(
      200,
      '{"id":"c1","nombre":"Marta","telefono":"5555-0101","puedeFiar":true,"limite":null,'
      '"saldo":"0","saldoEn":"2027-01-09T16:00:01Z"}',
      pedidos.add,
    ).cambiarFiado(dueno, 'c1', puedeFiar: true);
    await conRespuesta(
      200,
      '{"bloquea":true}',
      pedidos.add,
    ).cambiarLimiteBloquea(dueno, true);

    expect(devuelto.id, 'e1');
    expect(
      [for (final p in pedidos) (p.url.path, jsonDecode(p.body))].toString(),
      '[(/negocios/n1/anticipos-devueltos/d1, {monto: 5}), '
      '(/negocios/n1/clientes/c1/fiado, {puedeFiar: true, limite: null}), '
      '(/negocios/n1/limite-de-fiado, {bloquea: true})]',
    );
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
      '{"viajeId":"v1","lineas":[{"encargoId":"e1","lineaId":"l1","productoId":null,'
      '"marca":{"estado":"comprado","cantidad":"2","proveedorId":null,"precio":"285.50"},'
      '"marcaEn":"2026-12-28T15:00:00Z","proveedorId":null,"proveedorEn":null,'
      '"deLaTienda":null,"deLaTiendaEn":null}],'
      '"proveedores":[],"deProductos":[],'
      '"existencias":{"p1":"-2"},"minimos":{"p1":"4.000"}}',
    ).listaDeCompras(dueno);

    expect(datos.viajeId, 'v1');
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
        viajeId: 'v1',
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
      'viajeId': 'v1',
      'marca': null,
      'proveedorId': null,
      'deLaTienda': {'cantidad': '5', 'agregado': true},
    });
    expect(jsonDecode(pedidos.last.body), {'minimo': null});
  });

  test('ve lo que llega y devuelve lo que vio al recibirlo', () async {
    final pedidos = <http.Request>[];
    final viaje = await conRespuesta(
      200,
      '{"viajeId":"v1","visto":"ab12","cosas":['
      '{"encargoId":"e1","productoId":null,"nombre":"Silla","cantidad":"2","costo":"300.25","destino":"apartado"},'
      '{"encargoId":"e2","productoId":null,"nombre":"Lámpara","cantidad":"1","costo":null,"destino":"existencias"},'
      '{"encargoId":"e3","productoId":"p1","nombre":"Arroz","cantidad":"1","costo":null,"destino":"yaEstaba"}]}',
      pedidos.add,
    ).porLlegar(dueno);
    await conRespuesta(
      200,
      '{"id":"v1"}',
      pedidos.add,
    ).llego(dueno, viaje, DateTime(2026, 12, 31, 23, 30));

    expect(viaje.cosas.map((c) => c.destino), Destino.values);
    expect(viaje.cosas.first.costo, Decimal.parse('300.25'));
    expect(viaje.cosas.map((c) => c.quedaPorCompletar), [false, true, false]);
    expect(pedidos.map((p) => '${p.method} ${p.url.path}'), [
      'GET /negocios/n1/viaje/por-llegar',
      'PUT /negocios/n1/viajes/v1/llego',
    ]);
    expect(jsonDecode(pedidos.last.body), {
      'visto': 'ab12',
      'fecha': '2026-12-31',
    });
  });

  test('lee lo que llegó sin costo y lo completa donde va', () async {
    final pedidos = <http.Request>[];
    final faltan = await conRespuesta(
      200,
      '[{"entradaId":"v1","numero":2,"encargoId":null,"lineaId":null,"nombre":"Arroz",'
      '"cantidad":"6","deQuien":"PriceSmart socio","fecha":"2026-12-31"},'
      '{"entradaId":null,"numero":null,"encargoId":"e1","lineaId":"l1","nombre":"Silla",'
      '"cantidad":"2","deQuien":"","fecha":"2026-12-31"}]',
      pedidos.add,
    ).sinCosto(dueno);
    final api = conRespuesta(200, '{"costo":"48.50"}', pedidos.add);
    for (final falta in faltan) {
      await api.completarCosto(dueno, falta, Decimal.parse('48.50'));
    }

    expect(faltan.first.fecha, DateTime(2026, 12, 31));
    expect(pedidos.map((p) => '${p.method} ${p.url.path}'), [
      'GET /negocios/n1/entradas/sin-costo',
      'PUT /negocios/n1/entradas/v1/lineas/2/costo',
      'PUT /negocios/n1/encargos/e1/lineas/l1/costo',
    ]);
    expect(jsonDecode(pedidos.last.body), {'costo': '48.5'});
  });

  test('una Entrada con líneas sin costo suma solo lo que se sabe', () async {
    final entrada = (await conRespuesta(
      200,
      '[{"id":"v1","fecha":"2026-12-31","deQuien":"","nota":"","lineas":['
      '{"productoId":"p1","cantidad":"2","costo":"10.25"},'
      '{"productoId":"p2","cantidad":"1","costo":null}]}]',
    ).entradas(dueno)).single;

    expect(entrada.total, Decimal.parse('20.50'));
    expect(entrada.sinCosto, 1);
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

  test('si contesta la red y no el servidor, es sin conexión', () {
    expect(
      conRespuesta(200, '<html>Entre al wifi</html>').usuarios(),
      throwsA(isA<SinConexion>()),
    );
    final sinSeguridad = ApiHttp(
      Uri.parse('https://127.0.0.1:5080'),
      cliente: MockClient((_) async => throw const HandshakeException()),
    );
    expect(sinSeguridad.usuarios(), throwsA(isA<SinConexion>()));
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

  test('confirma un precio y lo baja exacto, con su fecha', () async {
    final pedidos = <http.Request>[];
    ApiHttp api(String cuerpo) => conRespuesta(200, cuerpo, pedidos.add);
    const deLaSilla =
        '{"encargoId":"e1","lineaId":"l1","productoId":null,"proveedorId":"ps",'
        '"precio":"300.10","en":"2026-12-30T16:00:00.1234567Z","hasta":null}';

    final confirmado = await api(deLaSilla)
        .confirmarPrecio(dueno, cosaDeEncargo('e1', 'l1'), 'ps', d('300.10'));
    await api(deLaSilla)
        .confirmarPrecio(dueno, cosaDeLaTienda('p1'), 'ps', d('42.1'));
    final lista = await conRespuesta(
      200,
      '{"lineas":[],"deProductos":[],"existencias":{},"minimos":{},"codigos":{},'
      '"proveedores":[{"id":"ps","nombre":"Socio","telefono":"","nota":"",'
      '"busqueda":"https://ejemplo.com/{codigo}"}],"confirmados":[$deLaSilla]}',
    ).listaDeCompras(dueno);

    expect(pedidos.map((p) => '${p.method} ${p.url.path} ${p.body}'), [
      'POST /negocios/n1/encargos/e1/lineas/l1/precios-confirmados/ps {"precio":"300.1"}',
      'POST /negocios/n1/productos/p1/precios-confirmados/ps {"precio":"42.1"}',
    ]);
    expect(confirmado.precio, d('300.10'));
    // Lo guardado en el dispositivo se lee igual.
    for (final leida in [lista, DatosDeLista.deJson(lista.aJson())]) {
      expect(leida.confirmados.single.aJson(), confirmado.aJson());
      expect(
        leida.proveedores.proveedores.single.busqueda,
        'https://ejemplo.com/{codigo}',
      );
    }
  });

  test('lee los Viajes anteriores y quita un gasto', () async {
    late http.Request pedido;
    const dinero =
        '{"salidas":[{"id":"s1","monto":"500.25","en":"2026-12-30T18:00:00Z"}],'
        '"gastos":[{"id":"g1","motivo":"Gasolina","monto":"150","en":"2026-12-30T18:00:00Z"}]}';
    final viajes = await conRespuesta(
      200,
      '[{"id":"v1","llegoEl":"2026-12-31","cosas":[{"nombre":"Arroz 10 lb",'
      '"paraLaTienda":true,"cantidad":"6","costo":"48","precioDeVenta":"58"},'
      '{"nombre":"Café","paraLaTienda":false,"cantidad":"1","costo":null,'
      '"precioDeVenta":"90"}],"dinero":$dinero}]',
      (p) => pedido = p,
    ).viajesAnteriores(dueno);

    expect(pedido.url.path, '/negocios/n1/viajes');
    final viaje = viajes.single;
    expect(viaje.llegoEl, DateTime(2026, 12, 31));
    expect(viaje.dinero.efectivo, Decimal.parse('500.25'));
    expect(viaje.resumen.deLaTienda, Decimal.fromInt(60));
    expect(viaje.resumen.ganancia, Decimal.fromInt(-90));
    expect(viaje.resumen.sinPrecio, 1);

    await conRespuesta(200, '{"id":"g1"}', (p) => pedido = p).anotarGasto(
      const OperacionPendiente(
        id: 'g1',
        usuario: dueno,
        tipo: 'gasto',
        datos: {'motivo': 'Flete', 'monto': '40', 'viajeId': null},
      ),
    );
    expect((pedido.method, pedido.url.path), ('PUT', '/negocios/n1/gastos/g1'));
    expect(jsonDecode(pedido.body), {
      'motivo': 'Flete',
      'monto': '40',
      'viajeId': null,
    });

    await conRespuesta(
      200,
      '{"id":"g1"}',
      (p) => pedido = p,
    ).quitarGasto(dueno, 'g1');
    expect(
      (pedido.method, pedido.url.path),
      ('DELETE', '/negocios/n1/gastos/g1'),
    );
  });
}

Decimal d(String monto) => Decimal.parse(monto);
