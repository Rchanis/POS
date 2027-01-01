import 'dart:async';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:sqlite3/sqlite3.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// La Lista de compras en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  Producto producto(String id, String nombre) =>
      Producto(id: id, nombre: nombre, precio: d('58'));

  Existencias hay(String id, String cantidad) =>
      Existencias(productoId: id, cantidad: d(cantidad));

  ProveedorDeProducto de(
    String producto,
    String proveedor, {
    bool habitual = true,
    String? precio,
  }) => ProveedorDeProducto(
    productoId: producto,
    proveedorId: proveedor,
    habitual: habitual,
    ultimoPrecio: precio == null ? null : d(precio),
    ultimoPrecioFecha: precio == null ? null : DateTime(2026, 12, 20),
  );

  Encargo encargo(
    String id, {
    String cosa = 'Silla',
    String? productoId,
    String? costo,
    String precio = '342',
    EstadoDeLinea estado = EstadoDeLinea.pendiente,
  }) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: cosa,
        productoId: productoId,
        cantidad: d('2'),
        precio: d(precio),
        costoEstimado: costo == null ? null : d(costo),
        estado: estado,
      ),
    ],
  );

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..catalogo = [
        producto('aceite', 'Aceite'),
        producto('arroz', 'Arroz'),
        producto('cafe', 'Café'),
      ]
      ..susProveedores = [
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [
        de('aceite', 'ps', precio: '66.95'),
        de('aceite', 'pb', habitual: false, precio: '64'),
      ]
      ..loQueHay = [hay('aceite', '2'), hay('arroz', '9')]
      ..minimos = {'aceite': d('4'), 'arroz': d('4')}
      ..anotados = [encargo('e1', costo: '285')];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  CosaPorComprar cosa(String nombre) =>
      caja.compras.cosas.singleWhere((c) => c.nombre == nombre);

  Future<void> comprar(String nombre, {String? precio, String? cantidad}) {
    final c = cosa(nombre);
    return caja.compras.comprar(
      c,
      cantidad: cantidad == null ? c.cantidad : d(cantidad),
      proveedorId: c.proveedorId,
      precio: precio == null ? null : d(precio),
    );
  }

  /// Como un toque sin señal: espera a que falle el intento de subir.
  Future<void> sinRed(Future<void> Function() toque) async {
    api.conectada = false;
    await toque();
    await pumpEventQueue();
  }

  List<String> grupos() => [
    for (final (proveedor, cosas) in caja.compras.grupos)
      '${proveedor?.nombre}: ${cosas.map((c) => c.nombre).join(', ')}',
  ];

  test(
    'junta Encargos por comprar y Existencias bajas por Proveedor',
    () async {
      api.anotados = [
        encargo('e2', cosa: 'Aceite', productoId: 'aceite'),
        encargo('e1', costo: '285'),
        for (final e in [
          EstadoDeLinea.tienda,
          EstadoDeLinea.entregado,
          EstadoDeLinea.cancelado,
        ])
          encargo('x-${e.name}', cosa: e.name, estado: e),
      ];
      await caja.entrar(dueno);

      expect(grupos(), ['PriceSmart socio: Aceite, Aceite', 'null: Silla']);
      final [silla, delCliente, deLaTienda] = caja.compras.cosas;
      expect(silla.precioAnterior, d('285')); // el costo estimado
      expect((silla.cantidad, delCliente.cantidad), (d('2'), d('2')));
      expect(delCliente.precioAnterior, d('66.95'));
      expect(deLaTienda.encargo, isNull);
      expect(deLaTienda.cantidad, d('6')); // 4 × 2 − 2
    },
  );

  test('en o bajo el Mínimo; sin Mínimo solo lo negativo', () {
    for (final (cuanto, minimo, bajas) in [
      ('4', '4', true),
      ('3.999', '4', true),
      ('4.001', '4', false),
      ('0', '0', true),
      ('0', null, false),
      ('-1', null, true),
    ]) {
      expect(
        existenciasBajas(d(cuanto), minimo == null ? null : d(minimo)),
        bajas,
        reason: '$cuanto con Mínimo $minimo',
      );
    }
    expect(cantidadSugerida(d('4'), d('4')), d('4'));
    expect(cantidadSugerida(d('0'), d('0')), d('1'));
    expect(cantidadSugerida(d('1.5'), d('2')), d('2.5'));
    expect(cantidadSugerida(d('-3'), null), d('3'));
  });

  test('un Producto con Mínimo que nunca ha entrado también falta', () async {
    await caja.entrar(dueno);

    await caja.compras.ponerMinimo('cafe', d('3'));
    expect(cosa('Café').cantidad, d('6'));
    await caja.sincronizar();
    expect(cosa('Café').cantidad, d('6'));

    await caja.compras.ponerMinimo('cafe', null);
    expect(caja.compras.cosas.map((c) => c.nombre), ['Silla', 'Aceite']);
  });

  test('con Encargos apagada solo sale lo de la tienda', () async {
    api
      ..encendidas = {Funcion.compras}
      ..anotados = [
        encargo('e1'),
        encargo('e2', cosa: 'Mesa', estado: EstadoDeLinea.cancelado),
      ]
      ..delViaje[cosaDeEncargo('e2', 'l-e2')] = LineaDelViaje(
        cosaDeEncargo('e2', 'l-e2'),
        marca: const Marca(EstadoEnLista.comprado),
      );
    await caja.entrar(dueno);

    // La mesa ya se compró y su Encargo se canceló: ahora es para la tienda.
    expect(caja.compras.cosas.map((c) => c.nombre), ['Mesa', 'Aceite']);
  });

  test(
    'agregar a mano, cambiar la Cantidad y mover a otro Proveedor',
    () async {
      await caja.entrar(dueno);
      expect(caja.compras.porAgregar.map((p) => p.nombre), ['Arroz', 'Café']);

      await caja.compras.agregar('cafe');
      await caja.compras.planear(
        cosa('Café'),
        cantidad: d('3'),
        proveedorId: 'pb',
      );
      await caja.compras.planear(
        cosa('Silla'),
        cantidad: d('9'),
        proveedorId: 'ps',
      );
      await caja.compras.planear(
        cosa('Aceite'),
        cantidad: d('6'),
        proveedorId: 'pb',
      );
      await caja.sincronizar();

      expect(grupos(), [
        'PriceSmart empresas: Aceite, Café',
        'PriceSmart socio: Silla',
      ]);
      expect(cosa('Café').cantidad, d('3'));
      expect(cosa('Silla').cantidad, d('2'), reason: 'la pidió el Cliente');
      expect(cosa('Aceite').precioAnterior, d('64'));
      expect(api.deProductos.first.habitual, isTrue, reason: 'solo este Viaje');

      await caja.compras.quitarDeLaLista(cosa('Café'));
      expect(caja.compras.cosas.map((c) => c.nombre), ['Silla', 'Aceite']);
    },
  );

  test('marcar con precio opcional, corregir y quitar', () async {
    await caja.entrar(dueno);

    await comprar('Aceite');
    expect(cosa('Aceite').comprada, isTrue);
    expect(cosa('Aceite').precio, isNull);
    await comprar('Aceite', precio: '66.95', cantidad: '5');
    expect(
      (cosa('Aceite').precio, cosa('Aceite').cantidad),
      (d('66.95'), d('5')),
    );

    await caja.compras.regresar(cosa('Aceite'));
    expect(cosa('Aceite').comprada, isFalse);
    expect(cosa('Aceite').precio, isNull);
    expect(cosa('Aceite').cantidad, d('6'));
    expect(api.subidas, isEmpty, reason: 'con conexión va por su ruta');
    expect(base.cola('n1'), isEmpty);
  });

  test('lo comprado no cambia aunque cambien las Existencias', () async {
    await caja.entrar(dueno);
    await comprar('Aceite');

    api
      ..loQueHay = [hay('aceite', '50')]
      ..deProductos = [de('aceite', 'pb')];
    await caja.sincronizar();

    expect(cosa('Aceite').cantidad, d('6'));
    expect(cosa('Aceite').proveedorId, 'ps');
  });

  test(
    'lo comprado sale en el Encargo en camino, también sin conexión',
    () async {
      await caja.entrar(dueno);
      EstadoDeEncargo estado() => caja.encargos.lista.single.estado;

      await sinRed(() => comprar('Silla'));
      expect(estado(), EstadoDeEncargo.enCamino);
      await caja.compras.regresar(cosa('Silla'));
      expect(estado(), EstadoDeEncargo.porComprar);
      await comprar('Silla');

      api.conectada = true;
      await caja.sincronizar();

      expect(estado(), EstadoDeEncargo.enCamino);
      expect(
        api.anotados.single.lineas.single.estado,
        EstadoDeLinea.comprado,
        reason: 'lo ve el Cajero',
      );
    },
  );

  test('No había queda aparte, sin comprarse, y puede regresar', () async {
    await caja.entrar(dueno);

    await caja.compras.noHabia(cosa('Silla'));

    expect(cosa('Silla').estado, EstadoEnLista.noHabia);
    expect(grupos(), ['PriceSmart socio: Aceite']);
    expect(api.anotados.single.lineas.single.estado, EstadoDeLinea.pendiente);
    await caja.compras.regresar(cosa('Silla'));
    expect(grupos().last, 'null: Silla');
  });

  test(
    'sin conexión, cerrar la app y volver no pierde ni duplica nada',
    () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      var disco = BaseLocalSqlite.enArchivo(ruta);
      caja = Caja(api: api, base: disco);
      await caja.entrar(dueno);
      await sinRed(() => comprar('Aceite', precio: '70'));
      await sinRed(() => caja.compras.regresar(cosa('Aceite')));
      await sinRed(() => comprar('Aceite', precio: '66.95'));
      await sinRed(() => comprar('Silla'));
      disco.cerrar();

      disco = BaseLocalSqlite.enArchivo(ruta);
      addTearDown(disco.cerrar);
      caja = Caja(api: api, base: disco);
      await caja.entrar(dueno);
      expect(cosa('Aceite').precio, d('66.95'));
      expect(cosa('Aceite').porSubir, isTrue);
      expect(cosa('Silla').comprada, isTrue);

      api.conectada = true;
      await caja.sincronizar();
      await caja.sincronizar();

      expect(api.subidas, hasLength(4));
      expect(disco.cola('n1'), isEmpty);
      expect(api.delViaje.values.map((l) => l.marca!.precio), [
        d('66.95'),
        null,
      ]);
      expect(cosa('Aceite').precio, d('66.95'));
      expect(cosa('Aceite').porSubir, isFalse);
    },
  );

  test('si se pierde la respuesta, repetir no deshace lo de otro', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla'));
    api
      ..conectada = true
      ..pierdeRespuestas = true;
    await caja.sincronizar();
    final silla = cosaDeEncargo('e1', 'l-e1');
    // Mientras tanto, otro dispositivo la quitó.
    api.aplicarALaLista(
      'otro',
      CambioDeLista(
        cosa: silla,
        en: DateTime.now().toUtc().add(const Duration(minutes: 1)),
        marca: const Marca(EstadoEnLista.porComprar),
      ),
    );

    api.pierdeRespuestas = false;
    await caja.sincronizar();

    expect(cosa('Silla').comprada, isFalse);
    expect(caja.compras.rechazados, isEmpty);
  });

  test('lo nuevo de Salamá aparece sin perder lo marcado aquí', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla', precio: '300'));

    api
      ..conectada = true
      ..anotados = [encargo('e2', cosa: 'Mesa'), encargo('e1', precio: '350')];
    await caja.sincronizar();

    expect(caja.compras.cosas.map((c) => c.nombre), [
      'Silla',
      'Mesa',
      'Aceite',
    ]);
    expect(cosa('Silla').linea!.precio, d('350'));
    expect((cosa('Silla').comprada, cosa('Silla').precio), (true, d('300')));
  });

  for (final (estado, yaLlego) in [
    (EstadoDeLinea.cancelado, false),
    (EstadoDeLinea.tienda, true),
  ]) {
    test(
      'lo comprado sin conexión sigue a la vista si su línea quedó ${estado.name}',
      () async {
        await caja.entrar(dueno);
        await sinRed(() => comprar('Silla', precio: '300'));
        api
          ..conectada = true
          ..anotados = [encargo('e1', estado: estado)];

        await caja.sincronizar();

        expect(cosa('Silla').linea!.estado, estado);
        expect(
          (cosa('Silla').comprada, cosa('Silla').precio),
          (true, d('300')),
        );
        expect(cosa('Silla').yaLlego, yaLlego);
        expect(api.anotados.single.lineas.single.estado, estado);
        expect(caja.compras.rechazados, isEmpty);
      },
    );
  }

  test('una compra que perdió contra un cambio más nuevo se dice y se puede repetir', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla', precio: '300'));
    api
      ..conectada = true
      ..aplicarALaLista(
        'otro',
        CambioDeLista(
          cosa: cosaDeEncargo('e1', 'l-e1'),
          en: DateTime.now().toUtc().add(const Duration(minutes: 1)),
          marca: const Marca(EstadoEnLista.noHabia),
        ),
      );
    await caja.sincronizar();

    final fallido = caja.compras.rechazados.single;
    expect(fallido.op.rechazo, 'cambio_mas_nuevo');
    expect((fallido.nombre, fallido.cantidad), ('Silla', d('2')));
    expect(fallido.cambio.marca!.precio, d('300'));
    expect(cosa('Silla').estado, EstadoEnLista.noHabia);

    await caja.compras.reintentar(fallido);

    expect((cosa('Silla').comprada, cosa('Silla').precio), (true, d('300')));
    expect(caja.compras.rechazados, isEmpty);
    expect(base.cola('n1'), isEmpty);
  });

  test('si el servidor falla con una, se ve, se reintenta y no le gana a la última', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla'));
    final primera = base.cola('n1').single.id;
    await sinRed(() => caja.compras.regresar(cosa('Silla')));
    await sinRed(() => comprar('Aceite'));
    api
      ..conectada = true
      ..fallas = {primera};
    await caja.sincronizar();

    // Lo último de la silla subió: lo que falló ya no hace falta.
    expect(caja.compras.rechazados, isEmpty);
    expect(cosa('Silla').comprada, isFalse);

    api.fallas = {};
    await caja.sincronizar();
    expect(cosa('Silla').comprada, isFalse);
    expect(cosa('Aceite').comprada, isTrue);
    expect(base.cola('n1'), isEmpty);
  });

  test('una falla del servidor deja la marca a la vista y el motivo', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Aceite'));
    api
      ..conectada = true
      ..fallas = {base.cola('n1').single.id};
    await caja.sincronizar();

    expect(caja.compras.rechazados.single.op.rechazo, fallaDelServidor);
    expect(caja.compras.rechazados.single.nombre, 'Aceite');
    expect(cosa('Aceite').comprada, isTrue);

    api.fallas = {};
    await caja.sincronizar();
    expect(caja.compras.rechazados, isEmpty);
  });

  test('con conexión se ve al tocar y los toques llegan en orden', () async {
    await caja.entrar(dueno);
    final lenta = Completer<void>();
    api.demoraDeLista = lenta.future;

    final toques = [comprar('Silla')];
    expect(cosa('Silla').comprada, isTrue);
    toques.add(caja.compras.regresar(cosa('Silla')));
    toques.add(comprar('Silla', precio: '300'));
    await caja.sincronizar(); // ni subirlos dos veces ni perderlos al bajar
    expect((cosa('Silla').comprada, cosa('Silla').precio), (true, d('300')));
    lenta.complete();
    await Future.wait(toques);

    expect(api.subidas, isEmpty);
    expect(api.porLaRuta.map((c) => c.marca!.estado), [
      EstadoEnLista.comprado,
      EstadoEnLista.porComprar,
      EstadoEnLista.comprado,
    ]);
    expect(cosa('Silla').precio, d('300'));
    expect(base.cola('n1'), isEmpty);
  });

  test(
    'si se corta a medio camino, todo sigue en la cola y en orden',
    () async {
      await caja.entrar(dueno);
      final lenta = Completer<void>();
      api.demoraDeLista = lenta.future;
      final toques = [comprar('Silla'), caja.compras.regresar(cosa('Silla'))];
      api.conectada = false;
      lenta.complete();
      await Future.wait(toques);
      await pumpEventQueue();
      expect(base.cola('n1'), hasLength(2));

      api.conectada = true;
      await caja.sincronizar();

      expect(api.porLaRuta, isEmpty);
      expect(api.subidas, hasLength(2));
      expect(cosa('Silla').comprada, isFalse);
    },
  );

  test(
    'con Compras recién apagada en otro lado, se dice y no queda marcado',
    () async {
      await caja.entrar(dueno);
      api.encendidas = {Funcion.encargos};

      await expectLater(
        comprar('Silla'),
        throwsA(isA<Rechazo>().having((r) => r.codigo, 'c', 'funcion_apagada')),
      );
      expect(base.cola('n1'), isEmpty);
      expect(cosa('Silla').comprada, isFalse);

      await caja.sincronizar();
      expect(caja.usuario, dueno, reason: 'no lo saca de la Caja');
      expect(caja.compras.cosas, isEmpty);
    },
  );

  test('lo que no subió se ve aunque Compras ya esté apagada', () async {
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla'));
    api
      ..conectada = true
      ..encendidas = {}
      ..rechazosDeCola = {base.cola('n1').single.id: 'linea_desconocida'};

    await caja.sincronizar();

    expect(caja.compras.rechazados.single.op.rechazo, 'linea_desconocida');
  });

  test('un cambio hecho viendo otro siempre es más nuevo, aunque el reloj esté mal', () async {
    final manana = DateTime.now().toUtc().add(const Duration(days: 1));
    api.aplicarALaLista(
      'otro',
      CambioDeLista(
        cosa: cosaDeLaTienda('aceite'),
        en: manana,
        marca: Marca(EstadoEnLista.comprado, cantidad: d('6')),
      ),
    );
    await caja.entrar(dueno);

    await caja.compras.regresar(cosa('Aceite'));

    expect(api.porLaRuta.single.en.isAfter(manana), isTrue);
    expect(cosa('Aceite').comprada, isFalse);
  });

  test('a la Caja de un Cajero no llega nada de la lista', () async {
    final carpeta = Directory.systemTemp.createTempSync('pos');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final disco = BaseLocalSqlite.enArchivo('${carpeta.path}/caja.db');
    addTearDown(disco.cerrar);
    caja = Caja(api: api, base: disco);

    await caja.entrar(cajero);

    expect(api.pedidosDeLista, isEmpty);
    expect(caja.compras.datos, isNull);
    final crudo = sqlite3.open('${carpeta.path}/caja.db');
    addTearDown(crudo.close);
    expect(
      crudo.select('select datos from copia').join(),
      allOf(isNot(contains('66.95')), isNot(contains('PriceSmart'))),
    );

    // Tampoco lo del Dueño que usó la misma Caja.
    caja.salir();
    await caja.entrar(dueno);
    await sinRed(() => comprar('Silla', precio: '300'));
    api.rechazosDeCola = {disco.cola('n1').single.id: 'linea_desconocida'};
    caja.salir();
    api.conectada = true;
    await caja.entrar(cajero);
    expect(caja.compras.cosas, isEmpty);
    expect(caja.compras.rechazados, isEmpty);
    expect(api.subidas.single.$1, dueno);
  });
}
