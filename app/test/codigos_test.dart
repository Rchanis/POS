import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:sqlite3/sqlite3.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Los Códigos del proveedor en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  ProveedorDeProducto de(String producto, String proveedor, bool habitual) =>
      ProveedorDeProducto(
        productoId: producto,
        proveedorId: proveedor,
        habitual: habitual,
      );

  Encargo encargo(
    String id, {
    String? productoId,
    List<CodigoEnProveedor> codigos = const [],
  }) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: 'Silla $id',
        productoId: productoId,
        cantidad: d('1'),
        precio: d('342'),
        codigos: codigos,
      ),
    ],
  );

  const deLaSilla = CodigoEnProveedor('ps', '000777');

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {...Funcion.values}
      ..catalogo = [
        for (final (id, nombre) in [
          ('aceite', 'Aceite 123'),
          ('cafe', 'Café'),
          ('arroz', 'Arroz'),
        ])
          Producto(id: id, nombre: nombre, precio: d('58')),
      ]
      ..susProveedores = [
        const Proveedor(id: 'my', nombre: 'Mayoreo'),
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [de('aceite', 'ps', true), de('aceite', 'my', false)]
      ..minimos = {'aceite': d('4')}
      ..codigos = {
        'aceite': const [
          CodigoEnProveedor('ps', '0012345'),
          CodigoEnProveedor('my', 'AC-9'),
        ],
        'cafe': const [CodigoEnProveedor('my', '0012345')],
      }
      ..anotados = [
        encargo('e1', codigos: [deLaSilla]),
      ];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  CosaPorComprar cosa(String nombre) =>
      caja.compras.cosas.singleWhere((c) => c.nombre == nombre);

  Future<void> mover(String nombre, String proveedorId) {
    final c = cosa(nombre);
    return caja.compras.planear(
      c,
      cantidad: c.cantidad,
      proveedorId: proveedorId,
    );
  }

  List<String> encontrados(String escrito) => [
    for (final p in caja.productos)
      if (caja.codigos.coincide(p, escrito)) p.id,
  ];

  test('la lista muestra el código del Proveedor donde se compra', () async {
    await caja.entrar(dueno);
    expect(cosa('Aceite 123').codigo, '0012345');

    await mover('Aceite 123', 'my');
    expect(cosa('Aceite 123').codigo, 'AC-9');
    await mover('Aceite 123', 'pb');
    expect(cosa('Aceite 123').codigo, isNull);
  });

  test(
    'algo descrito se compra donde tiene código, hasta que se cambie',
    () async {
      await caja.entrar(dueno);
      expect(
        (cosa('Silla e1').proveedorId, cosa('Silla e1').codigo),
        ('ps', '000777'),
      );

      await mover('Silla e1', 'my');
      expect(
        (cosa('Silla e1').proveedorId, cosa('Silla e1').codigo),
        ('my', null),
      );
    },
  );

  test('sin señal, otra Caja abierta sobre lo guardado ve y busca', () async {
    await caja.entrar(dueno);
    api.conectada = false;
    final otra = Caja(api: api, base: base);
    await otra.entrar(dueno);

    expect(otra.compras.cosas.map((c) => c.codigo), ['000777', '0012345']);
    expect(
      otra.productos.where((p) => otra.codigos.coincide(p, 'ac-9')).single.id,
      'aceite',
    );
  });

  test('busca por nombre, por código completo o por cómo empieza', () async {
    await caja.entrar(dueno);

    // Dos Productos con el mismo código en Proveedores distintos: salen los dos.
    expect(encontrados(' 0012345 '), ['aceite', 'cafe']);
    expect(encontrados('001'), ['aceite', 'cafe']);
    expect(encontrados('12345'), isEmpty); // los ceros cuentan
    expect(encontrados('00'), isEmpty); // muy poco para saber
    expect(encontrados('123'), ['aceite']); // por su nombre
    expect(encontrados('arr'), ['arroz']);
    expect(encontrados(''), ['aceite', 'cafe', 'arroz']);

    api.codigos = {
      'arroz': const [CodigoEnProveedor('my', 'A1')],
    };
    await caja.sincronizar();
    expect(encontrados('a1'), ['arroz']);
  });

  test('guarda, corrige y quita el código de un Producto', () async {
    await caja.entrar(dueno);
    final arroz = cosaDeLaTienda('arroz');

    await caja.codigos.guardar(arroz, 'my', ' 00 12 ');
    expect(api.codigos['arroz'], [const CodigoEnProveedor('my', '00 12')]);
    expect(caja.codigos.en(arroz, 'my'), '00 12');

    await caja.codigos.guardar(arroz, 'my', '  ');
    expect(caja.codigos.en(arroz, 'my'), isNull);
    expect(api.codigos['arroz'], isEmpty);
  });

  test('guarda el código de algo descrito en su Encargo', () async {
    await caja.entrar(dueno);
    final silla = cosaDeEncargo('e1', 'l-e1');

    await caja.codigos.guardar(silla, 'my', 'S-1');

    expect(caja.codigos.de(silla), [
      deLaSilla,
      const CodigoEnProveedor('my', 'S-1'),
    ]);
    expect(cosa('Silla e1').codigo, '000777'); // sigue donde estaba
  });

  test(
    'propone el código del Proveedor que se llama parecido, sin guardarlo',
    () async {
      await caja.entrar(dueno);
      final aceite = cosaDeLaTienda('aceite');

      expect(
        caja.codigos.propuesto(aceite, 'pb'),
        const CodigoEnProveedor('ps', '0012345'),
      );
      expect(caja.codigos.en(aceite, 'pb'), isNull);
      // El que ya tiene el suyo no necesita propuesta.
      expect(caja.codigos.propuesto(aceite, 'ps'), isNull);
      // Mayoreo no se parece a ninguno.
      expect(caja.codigos.propuesto(cosaDeLaTienda('cafe'), 'ps'), isNull);
    },
  );

  test('dos Proveedores son la misma empresa por su primera palabra larga', () {
    for (final (uno, otro, iguales) in [
      ('PriceSmart empresas', 'pricesmart  SOCIO', true),
      ('La Torre zona 1', 'La Torre zona 5', true),
      ('La Torre', 'La Colonia', false),
      ('Café León socio', 'CAFE LEON', true),
      ('Don Leo', 'Don Leo', false), // sin una palabra larga no se adivina
    ]) {
      expect(mismaEmpresa(uno, otro), iguales, reason: '$uno / $otro');
    }
  });

  test('dice qué otro Producto tiene ese código en ese Proveedor', () async {
    await caja.entrar(dueno);

    expect(
      caja.codigos.otroCon(cosaDeLaTienda('arroz'), 'ps', ' 0012345 ')?.id,
      'aceite',
    );
    expect(
      caja.codigos.otroCon(cosaDeLaTienda('aceite'), 'ps', '0012345'),
      isNull,
    );
    expect(
      caja.codigos.otroCon(cosaDeLaTienda('arroz'), 'pb', '0012345'),
      isNull,
    );
  });

  for (final funcion in [Funcion.codigosDelProveedor, Funcion.compras]) {
    test('sin ${funcion.name} no hay códigos; al encenderla vuelven', () async {
      await caja.entrar(dueno);

      await caja.cambiarFuncion(funcion, false);
      api.conectada = false; // ni con lo que quedó guardado
      expect(caja.codigos.de(cosaDeLaTienda('aceite')), isEmpty);
      expect(caja.encargos.lista.single.lineas.single.codigos, isEmpty);
      expect(caja.compras.cosas.every((c) => c.codigo == null), isTrue);
      expect(encontrados('0012345'), isEmpty);

      api.conectada = true;
      await caja.sincronizar();
      await caja.cambiarFuncion(funcion, true);
      await pumpEventQueue();
      expect(cosa('Aceite 123').codigo, '0012345');
      expect(caja.encargos.lista.single.lineas.single.codigos, [deLaSilla]);
    });
  }

  test(
    'lo anotado sin señal con código sube entero aunque se haya apagado',
    () async {
      await caja.entrar(dueno);
      api.conectada = false;
      await caja.encargos.anotar(encargo('e2', codigos: [deLaSilla]), {});
      await pumpEventQueue();
      expect(cosa('Silla e2').codigo, '000777');

      api
        ..conectada = true
        ..encendidas = {Funcion.encargos, Funcion.compras};
      await caja.sincronizar();

      expect(caja.cola.hayPorSubir, isFalse);
      expect(api.anotados.first.lineas.single.codigos, [deLaSilla]);
      expect(
        caja.encargos.lista.every((e) => e.lineas.single.codigos.isEmpty),
        isTrue,
      );
    },
  );

  test('lo que espera en la cola tampoco lo muestra si se apagó', () async {
    await caja.entrar(dueno);
    await caja.cambiarFuncion(Funcion.codigosDelProveedor, false);
    api.conectada = false;
    await caja.encargos.anotar(encargo('e2', codigos: [deLaSilla]), {});
    await pumpEventQueue();

    expect(caja.encargos.lista.first.id, 'e2');
    expect(caja.encargos.lista.first.lineas.single.codigos, isEmpty);
    expect(cosa('Silla e2').codigo, isNull);
  });

  test(
    'el Cajero que comparte el dispositivo no los ve ni los guarda',
    () async {
      final carpeta = Directory.systemTemp.createTempSync();
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      final compartida = BaseLocalSqlite.enArchivo(ruta);
      final caja = Caja(api: api, base: compartida);
      await caja.entrar(cajero);
      caja.salir();
      await caja.entrar(dueno);
      api.conectada = false;
      await caja.encargos.anotar(encargo('e2', codigos: [deLaSilla]), {});
      await pumpEventQueue();
      caja.salir();

      await caja.entrar(cajero);
      void nadaDeCodigos() {
        expect(caja.encargos.lista.length, 2);
        expect(
          caja.encargos.lista.every((e) => e.lineas.single.codigos.isEmpty),
          isTrue,
        );
        expect(caja.codigos.de(cosaDeLaTienda('aceite')), isEmpty);
        expect(
          caja.productos.where((p) => caja.codigos.coincide(p, '0012345')),
          isEmpty,
        );
      }

      nadaDeCodigos();
      api.conectada = true;
      // Lo sube el Cajero, a nombre del Dueño.
      await caja.sincronizar();
      nadaDeCodigos();
      expect(api.anotados.first.lineas.single.codigos, [deLaSilla]);
      compartida.cerrar();

      final archivo = sqlite3.open(ruta);
      addTearDown(archivo.close);
      final suyo = archivo.select(
        "select clave, datos from copia where clave not like '%/${dueno.id}'",
      );
      expect(suyo.map((f) => f['clave']), contains('encargos/${cajero.id}'));
      for (final fila in suyo) {
        expect(fila['datos'], isNot(contains('000777')), reason: fila['clave']);
        expect(
          fila['datos'],
          isNot(contains('0012345')),
          reason: fila['clave'],
        );
      }
    },
  );
}
