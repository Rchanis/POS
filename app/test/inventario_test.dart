import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/inventario.dart';

import 'api_falsa.dart';

/// Entradas y Proveedores en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa()
      ..susProveedores = [
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  BorradorDeEntrada borrador({String cantidad = '2', String costo = '48.50'}) =>
      BorradorDeEntrada()
        ..deQuien = 'Don Chepe'
        ..proveedorId = 'ps'
        ..lineas.add(
          LineaDeBorrador(caja.productos.single)
            ..cantidad = cantidad
            ..costo = costo,
        );

  test('con Compras apagada la Entrada lleva el texto libre', () async {
    await caja.entrar(dueno);

    final guardada = await caja.inventario.registrar(borrador());

    expect(guardada.deQuien, 'Don Chepe');
    expect(api.proveedorDe[guardada.id], isNull);
    expect(guardada.total, Decimal.parse('97'));
  });

  test('con Compras encendida lleva el Proveedor y no el texto', () async {
    api.encendidas = {Funcion.compras};
    await caja.entrar(dueno);

    final guardada = await caja.inventario.registrar(borrador());

    expect(api.proveedorDe[guardada.id], 'ps');
    expect(guardada.deQuien, 'PriceSmart socio');
  });

  test('si se perdió la respuesta, reintentar no la duplica', () async {
    await caja.entrar(dueno);
    final mismo = caja.inventario.borrador = borrador();
    api.perderRespuesta = true;

    await expectLater(
      caja.inventario.registrar(mismo),
      throwsA(isA<SinConexion>()),
    );
    expect(caja.inventario.borrador, mismo);
    await caja.inventario.registrar(mismo);

    expect(api.registradas, hasLength(1));
    expect(caja.inventario.borrador, isNull);
  });

  test('sin conexión no registra nada', () async {
    await caja.entrar(dueno);
    api.conectada = false;

    await expectLater(
      caja.inventario.registrar(borrador()),
      throwsA(isA<SinConexion>()),
    );
    await expectLater(caja.inventario.entradas(), throwsA(isA<SinConexion>()));

    expect(api.registradas, isEmpty);
  });

  test('solo está completa con Cantidades y Costos que sirven', () async {
    await caja.entrar(dueno);

    expect(BorradorDeEntrada().completo, isFalse);
    expect(borrador(cantidad: '1.125', costo: '1,234.50').completo, isTrue);
    for (final (cantidad, costo) in [
      ('', '1'),
      ('1', ''),
      ('0', '1'),
      ('-1', '1'),
      ('1.2345', '1'),
      ('1', '1.005'),
      ('1', '12,5'), // no adivina si la coma es decimal
      ('uno', '1'),
      ('10000000000', '1'),
    ]) {
      expect(
        borrador(cantidad: cantidad, costo: costo).completo,
        isFalse,
        reason: '$cantidad × $costo',
      );
    }
  });

  test('suma cada línea redondeada al centavo', () async {
    await caja.entrar(dueno);
    final dos = borrador(cantidad: '0.333', costo: '10.01')
      ..lineas.add(
        LineaDeBorrador(caja.productos.single)
          ..cantidad = '0.333'
          ..costo = '10.01',
      );

    // 0.333 × 10.01 = 3.33333
    expect(dos.total, Decimal.parse('6.66'));
  });

  test('con Compras apagada no pide los Proveedores', () async {
    await caja.entrar(dueno);
    expect((await caja.inventario.entradas()).compras, isNull);

    api.encendidas = {Funcion.compras};
    await caja.sincronizar();
    expect(
      (await caja.inventario.entradas()).compras!.proveedores,
      hasLength(2),
    );
  });

  test('un Producto muestra primero a su Proveedor habitual', () async {
    api.encendidas = {Funcion.compras};
    await caja.entrar(dueno);

    final inventario = caja.inventario;
    var compras = await inventario.compras();
    compras = await inventario.agregarProveedor(compras, 'p1', 'pb');
    compras = await inventario.agregarProveedor(compras, 'p1', 'ps');
    compras = await inventario.ponerHabitual(compras, 'p1', 'ps');

    expect(compras.deProducto('p1').map((p) => p.proveedorId), ['ps', 'pb']);
    expect(compras.deProducto('otro'), isEmpty);
  });

  test('salir olvida la Entrada a medias', () async {
    await caja.entrar(dueno);
    caja.inventario.borrador = borrador();

    caja.salir();

    expect(caja.inventario.borrador, isNull);
  });
}
