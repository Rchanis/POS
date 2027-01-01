import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/viaje.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

Matcher rechazado(String codigo) =>
    throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', codigo));

/// Recibir el Viaje, en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() async {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..loQueHay = [Existencias(productoId: 'p1', cantidad: d('2'))]
      ..minimos = {'p1': d('4')}
      ..anotados = [
        Encargo(
          id: 'e1',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            LineaDeEncargo(
              id: 'l1',
              descripcion: 'Silla',
              cantidad: d('2'),
              precio: d('342'),
            ),
          ],
        ),
      ];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
    await caja.entrar(dueno);
  });

  tearDown(() => base.cerrar());

  CosaPorComprar cosa(String nombre) =>
      caja.compras.cosas.singleWhere((c) => c.nombre == nombre);

  Future<void> comprar(String nombre, {String? precio}) => caja.compras.comprar(
    cosa(nombre),
    cantidad: cosa(nombre).cantidad,
    proveedorId: null,
    precio: precio == null ? null : d(precio),
  );

  /// Otro dispositivo cierra el Viaje con lo que ya está en el servidor.
  Future<void> cierraOtro() async =>
      api.llego(dueno, await api.porLlegar(dueno), DateTime(2026, 12, 31));

  LineaDeEncargo silla() => caja.encargos.lista.single.lineas.single;

  test(
    'llega todo: lo del Cliente apartado y el Viaje siguiente vacío',
    () async {
      await comprar('Silla', precio: '300.25');
      await comprar('Arroz 10 lb');

      final viaje = await caja.viaje.porLlegar();
      expect(
        [for (final c in viaje.cosas) (c.nombre, c.destino, c.costo)],
        [
          ('Silla', Destino.apartado, d('300.25')),
          ('Arroz 10 lb', Destino.existencias, null),
        ],
      );
      expect(viaje.sinPrecio, 1);
      await caja.viaje.llego(viaje);

      expect(
        (silla().estado, silla().costo),
        (EstadoDeLinea.tienda, d('300.25')),
      );
      expect(caja.encargos.lista.single.enLaTienda, hasLength(1));
      expect(cosa('Arroz 10 lb').estado, EstadoEnLista.porComprar);
      expect(caja.compras.datos!.viajeId, 'v2');
      final hoy = DateTime.now();
      final fecha = api.llegadasPedidas.single;
      expect(
        (fecha.year, fecha.month, fecha.day),
        (hoy.year, hoy.month, hoy.day),
      );
    },
  );

  test('el Cajero no recibe el costo, ni queda guardado en su copia', () async {
    await comprar('Silla', precio: '300.25');
    await caja.viaje.llego(await caja.viaje.porLlegar());

    caja.salir();
    await caja.entrar(cajero);

    expect(silla().estado, EstadoDeLinea.tienda);
    expect(silla().costo, isNull);
    expect(base.encargos(cajero).single.lineas.single.costo, isNull);
  });

  test('sin conexión no recibe nada y dice por qué', () async {
    await comprar('Silla');
    final viaje = await caja.viaje.porLlegar();

    api.conectada = false;

    await expectLater(caja.viaje.porLlegar(), throwsA(isA<SinConexion>()));
    await expectLater(caja.viaje.llego(viaje), throwsA(isA<SinConexion>()));
    expect(silla().estado, EstadoDeLinea.comprado);
    expect(api.cerrados, isEmpty);
  });

  test('lo marcado sin señal sube antes de ver lo que llega', () async {
    api.conectada = false;
    await comprar('Silla', precio: '300');
    await pumpEventQueue();
    expect(caja.sinConexion, isTrue);
    await expectLater(caja.viaje.porLlegar(), throwsA(isA<SinConexion>()));

    api.conectada = true;

    expect((await caja.viaje.porLlegar()).cosas.single.costo, d('300'));
  });

  test('espera lo que se acaba de marcar', () async {
    final respuesta = Completer<void>();
    api.demoraDeLista = respuesta.future;
    final marca = comprar('Silla');
    final viaje = caja.viaje.porLlegar();
    await pumpEventQueue();

    respuesta.complete();

    expect((await viaje).cosas.single.nombre, 'Silla');
    await marca;
  });

  test('si el servidor falla con una compra, no cierra sin ella', () async {
    await comprar('Silla');
    final viaje = await caja.viaje.porLlegar();
    api.conectada = false;
    await comprar('Arroz 10 lb');
    await pumpEventQueue();
    api
      ..conectada = true
      ..fallas = {for (final op in base.cola('n1')) op.id};

    await expectLater(caja.viaje.llego(viaje), rechazado('compras_sin_subir'));
    expect(api.cerrados, isEmpty);
  });

  test('lo marcado después de ver obliga a ver otra vez', () async {
    await comprar('Silla');
    final viaje = await caja.viaje.porLlegar();
    await comprar('Arroz 10 lb');

    await expectLater(caja.viaje.llego(viaje), rechazado('viaje_cambio'));
    expect(api.cerrados, isEmpty);

    await caja.viaje.llego(await caja.viaje.porLlegar());
    expect(api.registradas.single.lineas, hasLength(1));
  });

  test('si se pierde la respuesta, repetirlo no hace otra Entrada', () async {
    await comprar('Arroz 10 lb');
    final viaje = await caja.viaje.porLlegar();
    api.pierdeRespuestas = true;
    await expectLater(caja.viaje.llego(viaje), throwsA(isA<SinConexion>()));
    api.pierdeRespuestas = false;

    await caja.viaje.llego(viaje);

    expect(api.registradas, hasLength(1));
    expect(caja.compras.datos!.viajeId, 'v2');
  });

  group('lo comprado sin señal que sube cuando otro ya cerró el Viaje', () {
    setUp(() async {
      await comprar('Arroz 10 lb');
      await caja.sincronizar();
      api.conectada = false;
      await comprar('Silla', precio: '300');
      await pumpEventQueue();
      api.conectada = true;
      await cierraOtro();
      await caja.sincronizar();
    });

    test('queda a la vista y no cae solo en el siguiente', () async {
      final fallido = caja.compras.rechazados.single;
      expect(
        (fallido.nombre, fallido.op.rechazo, fallido.cambio.marca!.precio),
        ('Silla', 'viaje_cerrado', d('300')),
      );
      expect((await caja.viaje.porLlegar()).cosas, isEmpty);
    });

    test('marcarlo de nuevo lo pone en el Viaje de ahora', () async {
      await caja.compras.reintentar(caja.compras.rechazados.single);

      expect(caja.compras.rechazados, isEmpty);
      expect((await caja.viaje.porLlegar()).cosas.single.costo, d('300'));
    });

    test('si ese Viaje también se cerró, no se pierde', () async {
      await comprar('Arroz 10 lb');
      await caja.sincronizar();
      await cierraOtro();

      await expectLater(
        caja.compras.reintentar(caja.compras.rechazados.single),
        rechazado('viaje_cerrado'),
      );

      expect(caja.compras.rechazados.single.cambio.marca!.precio, d('300'));
    });

    test('si ya se compró otra vez, no pisa esa compra ni se borra', () async {
      await comprar('Silla', precio: '310');
      final fallido = caja.compras.rechazados.single;

      await expectLater(
        caja.compras.reintentar(fallido),
        rechazado('ya_comprada'),
      );

      expect(caja.compras.rechazados, hasLength(1));
      expect((await caja.viaje.porLlegar()).cosas.single.costo, d('310'));
    });
  });

  test(
    'marcar en un Viaje que otro cerró lo dice y muestra el siguiente',
    () async {
      await comprar('Arroz 10 lb');
      await caja.sincronizar();
      await cierraOtro();

      await expectLater(comprar('Silla'), rechazado('viaje_cerrado'));
      await pumpEventQueue();
      expect(caja.compras.datos!.viajeId, 'v2');

      await comprar('Silla');
      expect((await caja.viaje.porLlegar()).cosas.single.nombre, 'Silla');
    },
  );

  test('completa lo que llegó sin costo', () async {
    await comprar('Arroz 10 lb');
    await caja.viaje.llego(await caja.viaje.porLlegar());
    final falta = (await caja.inventario.entradas()).sinCosto.single;
    expect((falta.nombre, falta.cantidad), ('Arroz 10 lb', d('6')));

    await caja.inventario.completarCosto(falta, d('48.50'));

    expect(api.completados.single, (falta, d('48.50')));
    expect((await caja.inventario.entradas()).sinCosto, isEmpty);
  });
}
