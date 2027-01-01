import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/id.dart';
import 'package:sqlite3/sqlite3.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Encargos en el motor de la Caja: lo que baja, la cola sin conexión y quién ve el costo.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa()..encendidas = {Funcion.encargos};
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  Encargo encargo(String id, {String? costo, String? fotoId}) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    nota: 'Color claro',
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: 'Silla $id',
        cantidad: d('2'),
        precio: d('342.50'),
        costoEstimado: costo == null ? null : d(costo),
        fotoId: fotoId,
      ),
    ],
  );

  /// Anota sin red, y espera a que falle el intento de subir.
  Future<void> anotarSinRed(Encargo e, [Map<String, Uint8List>? fotos]) async {
    api.conectada = false;
    await caja.encargos.anotar(e, fotos ?? {});
    await pumpEventQueue();
  }

  test('con conexión se anota por su ruta y se ve en seguida', () async {
    await caja.entrar(dueno);

    await caja.encargos.anotar(encargo('e1', costo: '285'), {
      'f1': Uint8List.fromList([1, 2]),
    });

    final leido = caja.encargos.lista.single;
    expect(leido.porSubir, isNull);
    expect(leido.lineas.single.costoEstimado, d('285'));
    expect(leido.totalPorEntregar, d('685'));
    expect(api.subidas, isEmpty);
    expect(api.fotos.keys, ['f1']);
    expect(caja.encargos.cliente(leido.clienteId)!.nombre, 'Marta Pérez');
  });

  test(
    'con conexión, una Función apagada se dice y no queda en la cola',
    () async {
      await caja.entrar(cajero);
      api.encendidas = {};

      await expectLater(
        caja.encargos.anotar(encargo('e1'), {}),
        throwsA(isA<Rechazo>()),
      );

      expect(caja.encargos.lista, isEmpty);
      expect(base.cola('n1'), isEmpty);
    },
  );

  test(
    'sin conexión sobrevive a cerrar la app, sube en orden y no se duplica',
    () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      var disco = BaseLocalSqlite.enArchivo(ruta);
      caja = Caja(api: api, base: disco);
      await caja.entrar(cajero);
      await anotarSinRed(encargo('e1', fotoId: 'f1'), {
        'f1': Uint8List.fromList([7]),
      });
      await anotarSinRed(encargo('e2'));
      expect(caja.sinConexion, isTrue);
      expect(caja.encargos.lista.map((e) => e.id), ['e2', 'e1']);
      disco.cerrar();

      disco = BaseLocalSqlite.enArchivo(ruta);
      addTearDown(disco.cerrar);
      caja = Caja(api: api, base: disco);
      await caja.entrar(cajero);
      expect(caja.encargos.lista.map((e) => e.porSubir != null), [true, true]);
      expect(await caja.encargos.foto('f1'), [7]);

      api.conectada = true;
      await caja.sincronizar();
      await caja.sincronizar();

      expect(api.subidas.map((s) => s.$2), ['e1', 'e2']);
      expect(api.fotos['f1'], [7]);
      expect(api.anotados.map((e) => e.id), ['e2', 'e1']);
      expect(caja.encargos.lista.map((e) => e.porSubir), [null, null]);
      expect(caja.sinConexion, isFalse);
    },
  );

  test(
    'si se pierde la respuesta, se reintenta con el mismo id y no se duplica',
    () async {
      await caja.entrar(cajero);
      api.pierdeRespuestas = true;
      await caja.encargos.anotar(encargo('e1'), {});
      await pumpEventQueue();
      expect(caja.encargos.lista.single.porSubir, isNotNull);

      api.pierdeRespuestas = false;
      await caja.sincronizar();

      expect(api.subidas.map((s) => s.$2), ['e1', 'e1']);
      expect(api.anotados, hasLength(1));
      expect(caja.encargos.lista.single.porSubir, isNull);
    },
  );

  test(
    'si la app se cierra mientras se guarda con conexión, no se pierde',
    () async {
      await caja.entrar(cajero);
      final lenta = Completer<void>();
      api.demoraDeAnotar = lenta.future;
      final guardando = caja.encargos.anotar(encargo('e1', fotoId: 'f1'), {
        'f1': Uint8List.fromList([7]),
      });
      await pumpEventQueue();

      expect(base.cola('n1').single.id, 'e1');
      await caja.sincronizar();
      expect(api.subidas, isEmpty, reason: 'ya va por su ruta');

      final otra = Caja(api: api, base: base); // como al volver a abrir
      await otra.entrar(cajero);
      expect(api.anotados.single.id, 'e1');

      lenta.complete();
      await guardando;
      expect(api.anotados, hasLength(1));
      expect(base.cola('n1'), isEmpty);
      expect(caja.encargos.lista.single.porSubir, isNull);
    },
  );

  test('si lo rechazan cuando ya salió, queda a la vista', () async {
    await caja.entrar(cajero);
    final lenta = Completer<void>();
    api.demoraDeAnotar = lenta.future;
    final guardando = caja.encargos.anotar(encargo('e1'), {});
    await pumpEventQueue();
    api.encendidas = {};
    caja.salir();
    lenta.complete();
    await expectLater(guardando, throwsA(isA<Rechazo>()));

    await caja.entrar(dueno);

    expect(
      caja.encargos.rechazados.single.porSubir!.rechazo,
      'funcion_apagada',
    );
  });

  test('dos sincronizaciones a la vez suben cada cosa una vez', () async {
    await caja.entrar(cajero);
    await anotarSinRed(encargo('e1'));
    api.conectada = true;
    final lenta = Completer<void>();
    api.demoraDeCola = lenta.future;

    final dos = [caja.sincronizar(), caja.sincronizar()];
    await pumpEventQueue();
    lenta.complete();
    await Future.wait(dos);

    expect(api.subidas, hasLength(1));
    expect(caja.encargos.lista.single.porSubir, isNull);
  });

  test('sube aunque hayan apagado la Función', () async {
    await caja.entrar(cajero);
    await anotarSinRed(encargo('e1'));
    api
      ..conectada = true
      ..encendidas = {};

    await caja.sincronizar();

    expect(api.anotados.single.id, 'e1');
  });

  test(
    'lo rechazado se queda con su motivo y no detiene a los demás',
    () async {
      await caja.entrar(cajero);
      await anotarSinRed(encargo('e1'));
      await anotarSinRed(encargo('e2'));
      api
        ..conectada = true
        ..rechazosDeCola = {'e1': 'cliente_desconocido'};
      await caja.sincronizar();
      await caja.sincronizar();

      expect(api.subidas.map((s) => s.$2), ['e1', 'e2']);
      caja = Caja(api: api, base: base);
      await caja.entrar(dueno);
      final rechazado = caja.encargos.rechazados.single;
      expect(rechazado.id, 'e1');
      expect(rechazado.porSubir!.rechazo, 'cliente_desconocido');

      api.rechazosDeCola = {};
      await caja.cola.reintentar('e1');
      expect(caja.encargos.rechazados, isEmpty);
      expect(api.anotados, hasLength(2));
    },
  );

  test('la cola lleva otros tipos, que no son Encargos', () async {
    await caja.entrar(cajero);
    final subidos = <String>[];
    caja.cola.alSubir['otro'] = (op) => subidos.add(op.id);
    api.conectada = false;
    for (final (id, tipo) in [('o1', 'otro'), ('s1', 'sin_registrar')]) {
      await caja.cola.hacer(
        OperacionPendiente(
          id: id,
          usuario: cajero,
          tipo: tipo,
          datos: const {'monto': '50'},
        ),
      );
    }
    await anotarSinRed(encargo('e1'));
    expect(caja.cola.de('otro').single.datos, {'monto': '50'});
    expect(caja.encargos.lista.single.id, 'e1');

    api.conectada = true;
    await caja.sincronizar();

    expect(api.subidas.map((s) => s.$2), ['o1', 's1', 'e1']);
    expect(subidos, ['o1']);
    expect(base.cola('n1'), isEmpty);
    expect(caja.encargos.lista.single.id, 'e1');
  });

  for (final culpable in ['e1', 'f1']) {
    test(
      'si el servidor falla con $culpable, los demás suben y baja lo nuevo',
      () async {
        await caja.entrar(cajero);
        await anotarSinRed(encargo('e1', fotoId: 'f1'), {
          'f1': Uint8List.fromList([7]),
        });
        await anotarSinRed(encargo('e2'));
        api
          ..conectada = true
          ..fallas = {culpable}
          ..anotados = [encargo('e0')];

        await caja.sincronizar();

        expect(caja.sinConexion, isFalse);
        expect(api.anotados.map((e) => e.id), ['e2', 'e0']);
        expect(caja.encargos.lista.map((e) => e.id), ['e1', 'e2', 'e0']);
        final fallido = caja.encargos.rechazados.single;
        expect(fallido.id, 'e1');
        expect(fallido.porSubir!.rechazo, fallaDelServidor);

        api.fallas = {};
        await caja.sincronizar(); // se reintenta sin que nadie lo toque

        expect(api.anotados.map((e) => e.id), ['e1', 'e2', 'e0']);
        expect(caja.encargos.rechazados, isEmpty);
        expect(base.cola('n1'), isEmpty);
      },
    );
  }

  test('si falla después de guardar, reintentar no duplica', () async {
    await caja.entrar(cajero);
    await anotarSinRed(encargo('e1'));
    api
      ..conectada = true
      ..fallas = {'e1'}
      ..fallaDespuesDeGuardar = true;
    await caja.sincronizar();

    api.fallas = {};
    await caja.sincronizar();

    expect(api.anotados, hasLength(1));
    expect(caja.encargos.lista.single.porSubir, isNull);
  });

  test(
    'si el servidor falla al anotar con conexión, queda a la vista',
    () async {
      await caja.entrar(cajero);
      api.fallas = {'e1'};

      await caja.encargos.anotar(encargo('e1'), {});
      await pumpEventQueue();

      expect(caja.encargos.rechazados.single.id, 'e1');
      api.fallas = {};
      await caja.cola.reintentar('e1');
      expect(api.anotados.single.id, 'e1');
      expect(caja.encargos.rechazados, isEmpty);
    },
  );

  test('si se va la red, lo que falló y lo demás siguen en orden', () async {
    await caja.entrar(cajero);
    await anotarSinRed(encargo('e1'));
    await anotarSinRed(encargo('e2'));
    api
      ..conectada = true
      ..fallas = {'e1', 'e2'};
    await caja.sincronizar();
    api.conectada = false;
    await caja.sincronizar();
    expect(caja.sinConexion, isTrue);
    expect(base.cola('n1').map((op) => op.id), ['e1', 'e2']);

    api
      ..conectada = true
      ..fallas = {};
    await caja.sincronizar();

    expect(api.anotados.map((e) => e.id), ['e2', 'e1']);
  });

  test('descartar quita del dispositivo solo ese', () async {
    await caja.entrar(cajero);
    await anotarSinRed(encargo('e1'), {
      'f1': Uint8List.fromList([7]),
    });
    await anotarSinRed(encargo('e2'));

    caja.cola.descartar('e1');

    expect(caja.encargos.lista.single.id, 'e2');
    expect(base.fotoPorSubir('f1'), isNull);
  });

  test(
    'sube a nombre de quien lo anotó aunque ya haya otro en la Caja',
    () async {
      await caja.entrar(dueno);
      await anotarSinRed(encargo('e1', costo: '285'));
      caja.salir();
      api.conectada = true;

      await caja.entrar(cajero);

      expect(api.subidas.single.$1, dueno);
      expect(api.anotados.single.lineas.single.costoEstimado, d('285'));
    },
  );

  test('el Cajero no ve el costo del Dueño en la misma Caja, ni pendiente ni bajado', () async {
    await caja.entrar(dueno);
    await caja.encargos.anotar(encargo('e1', costo: '285'), {});
    await anotarSinRed(encargo('e2', costo: '99'));
    caja.salir();
    // La primera vez del Cajero, todavía sin conexión.
    await caja.entrar(cajero);
    Iterable<Decimal?> costos() =>
        caja.encargos.lista.map((e) => e.lineas.single.costoEstimado);
    expect(costos(), [null]);
    expect(caja.encargos.porcentaje, isNull);

    api.conectada = true;
    await caja.sincronizar();

    expect(costos(), [null, null]);
    expect(caja.encargos.porcentaje, isNull);
    expect(base.encargos(cajero).map((e) => e.lineas.single.costoEstimado), [
      null,
      null,
    ]);
    caja.salir();
    await caja.entrar(dueno);
    expect(costos(), [d('99'), d('285')]);
  });

  test('lo que guarda la Caja para el Cajero no trae el costo', () async {
    final carpeta = Directory.systemTemp.createTempSync('pos');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final disco = BaseLocalSqlite.enArchivo('${carpeta.path}/caja.db');
    addTearDown(disco.cerrar);
    api.anotados = [encargo('e1', costo: '777.77')];
    caja = Caja(api: api, base: disco);

    await caja.entrar(cajero);

    final crudo = sqlite3.open('${carpeta.path}/caja.db');
    addTearDown(crudo.close);
    final copias = crudo.select('select datos from copia').join();
    expect(copias, contains('Silla e1'));
    expect(copias, isNot(contains('777.77')));
  });

  test(
    'sin conexión se ven los Encargos, Clientes y porcentaje que bajaron',
    () async {
      api.anotados = [encargo('e1')];
      await caja.entrar(dueno);
      api.conectada = false;

      caja = Caja(api: api, base: base);
      await caja.entrar(dueno);

      expect(caja.encargos.lista.single.lineas.single.descripcion, 'Silla e1');
      expect(caja.encargos.clientes.single.nombre, 'Marta Pérez');
      expect(caja.encargos.porcentaje, d('20'));
    },
  );

  test('cambiar el precio pide conexión y deja el cambio a la vista', () async {
    api.anotados = [encargo('e1')];
    await caja.entrar(dueno);

    await caja.encargos.cambiarPrecio(
      'e1',
      caja.encargos.lista.single.lineas.single,
      d('350'),
    );

    final linea = caja.encargos.lista.single.lineas.single;
    expect(linea.precio, d('350'));
    expect(linea.cambios.single.antes, d('342.5'));
    api.conectada = false;
    await expectLater(
      caja.encargos.cambiarPrecio('e1', linea, d('1')),
      throwsA(isA<SinConexion>()),
    );
    expect(caja.encargos.lista.single.lineas.single.precio, d('350'));
  });

  test(
    'registrar un Cliente pide conexión y avisa si el teléfono ya existe',
    () async {
      await caja.entrar(cajero);
      const otra = Cliente(id: 'c2', nombre: 'Ana T.', telefono: '5555-0101');

      expect((await caja.encargos.registrarCliente(otra)).id, 'c1');
      expect(caja.encargos.clientes, hasLength(1));
      await caja.encargos.registrarCliente(otra, aunqueSeRepita: true);
      expect(caja.encargos.clientes.map((c) => c.nombre), [
        'Ana T.',
        'Marta Pérez',
      ]);

      api.conectada = false;
      await expectLater(
        caja.encargos.registrarCliente(otra),
        throwsA(isA<SinConexion>()),
      );
    },
  );

  test('el estado del Encargo se deduce de sus líneas', () {
    EstadoDeEncargo de(List<EstadoDeLinea> estados) => Encargo(
      id: 'e',
      clienteId: 'c1',
      anotadoEn: DateTime.utc(2027),
      lineas: [
        for (final e in estados)
          LineaDeEncargo(
            id: e.name,
            descripcion: 'x',
            cantidad: Decimal.one,
            precio: Decimal.one,
            estado: e,
          ),
      ],
    ).estado;
    const p = EstadoDeLinea.pendiente, c = EstadoDeLinea.comprado;
    const t = EstadoDeLinea.tienda, e = EstadoDeLinea.entregado;
    const x = EstadoDeLinea.cancelado;

    expect(de([p, p]), EstadoDeEncargo.porComprar);
    expect(de([p, c]), EstadoDeEncargo.enCamino);
    expect(de([p, t]), EstadoDeEncargo.llegoUnaParte);
    expect(de([c, t, e]), EstadoDeEncargo.llegoUnaParte);
    expect(de([t, t]), EstadoDeEncargo.listo);
    expect(de([t, e, x]), EstadoDeEncargo.listo);
    expect(de([e, p]), EstadoDeEncargo.porComprar);
    expect(de([e, x]), EstadoDeEncargo.entregado);
    expect(de([x, x]), EstadoDeEncargo.cancelado);
  });

  test(
    'el precio sugerido es costo más porcentaje, redondeado hacia arriba',
    () {
      expect(precioSugerido(d('66.95'), d('20')), d('81'));
      expect(precioSugerido(d('285'), d('20')), d('342'));
      expect(precioSugerido(d('4.05'), d('20')), d('5'));
      expect(precioSugerido(d('5'), d('20')), d('6'));
      expect(precioSugerido(d('10.10'), d('20')), d('12.5'));
      expect(precioSugerido(d('100'), d('32.5')), d('133'));
    },
  );

  test('los id son UUID v4 distintos', () {
    final ids = {for (var i = 0; i < 1000; i++) nuevoId()};
    expect(ids, hasLength(1000));
    expect(
      ids.first,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
  });

  group('los ejemplos que también prueba el servidor', () {
    final ejemplos = jsonDecode(
      File('../ejemplos/encargos.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    List<String> lista(String grupo, String cuales) =>
        ((ejemplos[grupo] as Map)[cuales] as List).cast<String>();
    Uint8List bytes(String hex) => Uint8List.fromList([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);

    test('enlaces', () {
      for (final e in lista('enlaces', 'validos')) {
        expect(enlaceValido(e), isTrue, reason: e);
      }
      for (final e in lista('enlaces', 'invalidos')) {
        expect(enlaceValido(e), isFalse, reason: e);
      }
    });

    test('fotos', () {
      for (final f in lista('fotosEnHex', 'validas')) {
        revisarFoto(bytes(f));
      }
      for (final f in lista('fotosEnHex', 'invalidas')) {
        expect(() => revisarFoto(bytes(f)), throwsA(isA<Rechazo>()), reason: f);
      }
    });
  });
}
