import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/cancelacion.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/venta.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Turnos, Anticipos y Corte en el motor de la Caja: numeración, cola sin conexión y cuadre.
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

  Encargo encargo(String id, {String precio = '1000'}) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: 'Silla',
        cantidad: d('1'),
        precio: d(precio),
      ),
    ],
  );

  /// El Dueño registra la Caja y entra el Cajero, con un Encargo de Q1,000 ya subido.
  Future<void> lista({String? fondo = '200'}) async {
    api.anotados = [encargo('e1')];
    await caja.usuarios(); // como la pantalla que los muestra
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    caja.salir();
    await caja.entrar(cajero);
    if (fondo != null) await caja.turnos.abrir(d(fondo));
    await pumpEventQueue();
  }

  Future<Anticipo> recibir(
    String monto, {
    String en = 'e1',
    MetodoDePago metodo = MetodoDePago.efectivo,
    String? referencia,
    Uint8List? foto,
  }) async {
    final anticipo = await caja.turnos.recibir(
      en,
      monto: d(monto),
      metodo: metodo,
      referencia: referencia,
      foto: foto,
    );
    await pumpEventQueue();
    return anticipo;
  }

  Encargo leido([String id = 'e1']) =>
      caja.encargos.lista.firstWhere((e) => e.id == id);

  Matcher rechaza(String codigo) =>
      throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', codigo));

  test('solo una Caja con Turno abierto recibe Anticipos', () async {
    api.anotados = [encargo('e1')];
    await caja.entrar(dueno);
    await expectLater(recibir('1'), rechaza('sin_caja'));

    await caja.turnos.registrar();
    expect(caja.turnos.registrada!.serie, 'C1');
    await expectLater(recibir('1'), rechaza('sin_turno'));

    await caja.turnos.abrir(d('0'));
    await recibir('1');
    await caja.turnos.cortar(d('1'));
    await expectLater(recibir('1'), rechaza('sin_turno'));
    expect(leido().falta, d('999'));
  });

  test('registrar pide conexión y repetirlo da la misma Caja', () async {
    await caja.entrar(dueno);
    api.conectada = false;
    await expectLater(caja.turnos.registrar(), throwsA(isA<SinConexion>()));
    expect(caja.turnos.registrada, isNull);

    api.conectada = true;
    api.pierdeRespuestas = true;
    await expectLater(caja.turnos.registrar(), throwsA(isA<SinConexion>()));
    api.pierdeRespuestas = false;
    await caja.turnos.registrar();

    expect(api.cajas, hasLength(1));
    expect(caja.turnos.registrada!.nombre, 'Caja 1');
  });

  test('lo que enciende el Dueño baja a la Caja registrada', () async {
    await lista();
    api
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..conComprobante = {MetodoDePago.tarjeta};

    await caja.sincronizar();

    expect(caja.encendida(Funcion.compras), isTrue);
    expect(caja.configuracion!.conComprobante, {MetodoDePago.tarjeta});
    expect(caja.turnos.registrada!.serie, 'C1');
  });

  test(
    'un Turno entero sin conexión, cerrando la app, sube en orden y cuadra',
    () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      base.cerrar();
      base = BaseLocalSqlite.enArchivo(ruta);
      caja = Caja(api: api, base: base);
      await lista(fondo: null);
      Future<void> reabrir() async {
        base.cerrar();
        base = BaseLocalSqlite.enArchivo(ruta);
        caja = Caja(api: api, base: base);
        await caja.entrar(cajero);
      }

      api.conectada = false;
      await caja.turnos.abrir(d('200.50'));
      await caja.encargos.anotar(encargo('e2', precio: '100.01'), {});
      final uno = await recibir('50.01', en: 'e2');
      await reabrir();
      final dos = await recibir('300', metodo: MetodoDePago.tarjeta);
      await recibir('41.99');
      await reabrir();
      final corte = await caja.turnos.cortar(d('280'));

      expect([uno.numero, dos.numero], ['C1-0001', 'C1-0002']);
      expect(corte.esperado, d('292.50'));
      expect(corte.diferencia, d('-12.50'));
      expect(leido('e2').falta, d('50'));
      expect(leido().anticipos.every((a) => a.porSubir != null), isTrue);
      expect(api.subidas, isEmpty);

      await reabrir();
      api.conectada = true;
      await caja.sincronizar();
      await caja.sincronizar();

      expect(api.tiposSubidos, [
        'turno',
        'encargo',
        'anticipo',
        'anticipo',
        'anticipo',
        'corte',
      ]);
      final subido = api.turnos.values.single;
      expect(
        (subido['fondoInicial'], subido['esperado'], subido['contado']),
        ('200.5', '292.5', '280'),
      );
      expect(
        [for (final e in api.anotados) ...e.anticipos.map((a) => a.numero)],
        ['C1-0001', 'C1-0002', 'C1-0003'],
      );
      expect(leido().anticipos.map((a) => a.porSubir), [null, null]);
      expect(leido('e2').falta, d('50'));
    },
  );

  test('dos pantallas de la misma Caja no dan el mismo número', () async {
    await lista();
    api.conectada = false;
    final otra = Caja(api: api, base: base); // otra ventana, la misma base
    await otra.entrar(cajero);

    final numeros = [
      for (final c in [caja, otra, caja, otra])
        (await c.turnos.recibir(
          'e1',
          monto: d('1'),
          metodo: MetodoDePago.efectivo,
        )).numero,
    ];

    expect(numeros, ['C1-0001', 'C1-0002', 'C1-0003', 'C1-0004']);
  });

  test('si guardar falla a medias, no queda ni Anticipo ni número', () async {
    await lista();
    api.conectada = false;
    await recibir('1');

    expect(
      () => base.juntos(() {
        final registrada = base.caja('n1')!;
        base.guardarCaja(
          'n1',
          CajaRegistrada.deJson({...registrada.aJson(), 'ultimoNumero': 9}),
        );
        throw StateError('se cerró');
      }),
      throwsStateError,
    );

    expect((await recibir('1')).numero, 'C1-0002');
  });

  group('el límite es lo que falta', () {
    test('la Caja no deja pasar lo que ya sabe', () async {
      await lista();
      await expectLater(recibir('1000.01'), rechaza('anticipo_de_mas'));
      await expectLater(recibir('0'), rechaza('datos_invalidos'));
      await expectLater(recibir('0.005'), rechaza('datos_invalidos'));
      await recibir('600');
      await expectLater(recibir('400.01'), rechaza('anticipo_de_mas'));
      expect((await recibir('400')).numero, 'C1-0002');
      expect(leido().falta, Decimal.zero);
    });

    test('si el servidor dice que no, el número se vuelve a usar', () async {
      await lista();
      api.anotados = [encargo('e1', precio: '100')]; // bajó y no lo sabe

      await expectLater(recibir('500'), rechaza('anticipo_de_mas'));

      expect(leido().anticipos, isEmpty);
      expect(caja.turnos.abierto!.anticipos, isEmpty);
      expect(base.cola('n1'), isEmpty);
      await caja.sincronizar();
      expect((await recibir('100')).numero, 'C1-0001');
    });

    test(
      'si ya se dio otro número, el que no cabía se queda y se ve de más',
      () async {
        await lista();
        api.anotados = [encargo('e1', precio: '100')];
        final lenta = Completer<void>();
        api.demoraDeAnticipo = lenta.future;
        final primero = recibir('500');
        await pumpEventQueue();
        api.conectada = false;
        final otra = Caja(api: api, base: base);
        await otra.entrar(cajero);
        await otra.turnos.recibir(
          'e1',
          monto: d('5'),
          metodo: MetodoDePago.efectivo,
        );
        api.conectada = true;
        lenta.complete();

        expect((await primero).numero, 'C1-0001');
        await caja.sincronizar();

        expect(leido().anticipos.map((a) => a.numero), ['C1-0001', 'C1-0002']);
        expect(leido().sobra, d('405'));
      },
    );

    test('si quien lo recibió ya salió, el dinero no se pierde', () async {
      await lista();
      api.anotados = [encargo('e1', precio: '100')];
      final lenta = Completer<void>();
      api.demoraDeAnticipo = lenta.future;
      final guardando = recibir('500');
      await pumpEventQueue();
      caja.salir();
      lenta.complete();
      await guardando;

      await caja.entrar(dueno);

      expect(leido().anticipos.single.monto, d('500'));
      expect(leido().sobra, d('400'));
    });

    test('tampoco si salió y volvió a entrar mientras se guardaba', () async {
      await lista();
      api.anotados = [encargo('e1', precio: '100')];
      final lenta = Completer<void>();
      api.demoraDeAnticipo = lenta.future;
      final guardando = recibir('500');
      await pumpEventQueue();
      caja.salir();
      await caja.entrar(cajero);
      lenta.complete();
      await guardando;
      await caja.sincronizar();

      expect(caja.turnos.abierto!.anticipos.single.monto, d('500'));
      expect(leido().sobra, d('400'));
    });

    test('ni si otra ventana de la app ya lo subió', () async {
      await lista();
      api.anotados = [encargo('e1', precio: '100')];
      final lenta = Completer<void>();
      api.demoraDeAnticipo = lenta.future;
      final guardando = recibir('500');
      await pumpEventQueue();
      final otra = Caja(api: api, base: base);
      await otra.entrar(cajero); // sube la cola
      expect(base.cola('n1'), isEmpty);
      lenta.complete();
      await guardando;

      expect(caja.turnos.abierto!.anticipos.single.numero, 'C1-0001');
      expect((caja.turnos.registrada!.numero), 'C1-0001');
    });

    test('el documento cuenta lo que otra Caja ya recibió', () async {
      await lista();
      api.anotados = [
        encargo('e1').conAnticipos([
          Anticipo(
            id: 'otro',
            numero: 'C2-0001',
            monto: d('300'),
            metodo: MetodoDePago.efectivo,
            usuario: 'Ana',
            recibidoEn: DateTime.utc(2027, 1, 9),
            total: d('1000'),
            dejado: d('300'),
          ),
        ]),
      ];

      final anticipo = await recibir('200');

      expect((anticipo.total, anticipo.dejado), (d('1000'), d('500')));
      expect(leido().falta, d('500'));
    });

    test('un número que el servidor ya tiene no se vuelve a dar', () async {
      await lista();
      api.anotados = [
        encargo('e1'),
        encargo('e2').conAnticipos([
          Anticipo(
            id: 'otro',
            numero: 'C1-0001',
            monto: d('1'),
            metodo: MetodoDePago.efectivo,
            usuario: 'Ana',
            recibidoEn: DateTime.utc(2027, 1, 9),
            total: d('1000'),
            dejado: d('1'),
          ),
        ]),
      ];

      await recibir('200');
      expect(caja.turnos.fallidas.single.rechazo, 'numero_repetido');

      expect((await recibir('50')).numero, 'C1-0002');
      expect(caja.cola.de('anticipo'), hasLength(1));
    });

    test('dos Cajas sin conexión: las dos quedan y se ve lo de más', () async {
      await lista();
      final otraBase = BaseLocalSqlite.enMemoria();
      addTearDown(otraBase.cerrar);
      final otra = Caja(api: api, base: otraBase);
      await otra.entrar(dueno);
      await otra.turnos.registrar();
      await otra.turnos.abrir(d('0'));
      await pumpEventQueue();
      api.conectada = false;
      await recibir('700');
      await otra.turnos.recibir(
        'e1',
        monto: d('700'),
        metodo: MetodoDePago.efectivo,
      );
      await pumpEventQueue();

      api.conectada = true;
      await caja.sincronizar();
      await otra.sincronizar();
      await caja.sincronizar();

      for (final c in [caja, otra]) {
        final e = c.encargos.lista.single;
        expect(e.anticipos.map((a) => a.numero), ['C1-0001', 'C2-0001']);
        expect((e.falta, e.sobra), (Decimal.zero, d('400')));
        expect(c.encargos.anticiposPorEntregar, d('1400'));
        // Cada gaveta cuenta solo lo suyo.
        expect(
          c.turnos.abierto!.esperado - c.turnos.abierto!.fondoInicial,
          d('700'),
        );
      }
    });
  });

  group('lo que no sube', () {
    test('un Anticipo espera a su Encargo y sube solo cuando entra', () async {
      await lista();
      api.conectada = false;
      await caja.encargos.anotar(encargo('e2'), {});
      await recibir('10', en: 'e2');
      api
        ..conectada = true
        ..rechazosDeCola['e2'] = 'cliente_desconocido';
      await caja.sincronizar();

      expect(api.tiposSubidos, ['turno', 'encargo']);
      expect(caja.encargos.rechazados.single.id, 'e2');
      expect(leido('e2').anticipos.single.porSubir!.rechazo, isNull);
      await expectLater(recibir('10', en: 'e2'), rechaza('encargo_no_subio'));

      // Tiene dinero de un Cliente: el Encargo no se puede descartar.
      expect(caja.cola.laEsperan('e2'), isTrue);
      caja.cola.descartar('e2');
      expect(leido('e2').falta, d('990'));

      api.rechazosDeCola.clear();
      await caja.cola.reintentar('e2');

      expect(base.cola('n1'), isEmpty);
      expect(leido('e2').anticipos.single.porSubir, isNull);
    });

    test(
      'si el servidor falla queda a la vista y no se cuenta dos veces',
      () async {
        await lista();
        api.conectada = false;
        final id = (await recibir('10')).id;
        api
          ..conectada = true
          ..fallas = {id}
          ..fallaDespuesDeGuardar = true;
        await caja.sincronizar();

        expect(caja.turnos.fallidas.single.rechazo, fallaDelServidor);
        expect(leido().anticipos, hasLength(1));
        expect(leido().falta, d('990'));

        api.fallas = {};
        await caja.sincronizar();
        expect(caja.turnos.fallidas, isEmpty);
        expect(api.anotados.single.anticipos, hasLength(1));
        expect(leido().falta, d('990'));
      },
    );

    test('el Turno siguiente espera al Corte que no ha subido', () async {
      await lista();
      api.conectada = false;
      await caja.turnos.cortar(d('200'));
      await caja.turnos.abrir(d('100'));
      await pumpEventQueue();
      final corte = base.cola('n1').first.id;
      api
        ..conectada = true
        ..fallas = {corte};
      await caja.sincronizar();

      expect(caja.turnos.fallidas.single.tipo, 'corte');
      expect(api.turnos, hasLength(1));

      api.fallas = {};
      await caja.sincronizar();
      expect(api.turnos, hasLength(2));
      expect(base.cola('n1'), isEmpty);
    });
  });

  test(
    'lo recibido se ve con el otro Usuario de la Caja sin conexión',
    () async {
      await lista();
      await recibir('300');
      api.conectada = false;
      caja.salir();

      await caja.entrar(dueno);

      expect(leido().falta, d('700'));
    },
  );

  test('con Comprobante pedido no se guarda sin referencia ni foto', () async {
    await lista();
    api.conComprobante = {MetodoDePago.transferencia};
    await caja.sincronizar();
    await expectLater(
      recibir('1', metodo: MetodoDePago.transferencia),
      rechaza('falta_comprobante'),
    );
    await recibir('1');
    await recibir('1', metodo: MetodoDePago.transferencia, referencia: 'A-77');
    api.conectada = false;
    final foto = Uint8List.fromList([0xff, 0xd8, 0xff]);
    await recibir('1', metodo: MetodoDePago.transferencia, foto: foto);

    final conFoto = leido().anticipos.last;
    expect(await caja.encargos.foto(conFoto.fotoId!), foto);
    api.conectada = true;
    await caja.sincronizar();
    expect(api.fotos[conFoto.fotoId], foto);
    expect(leido().anticipos[1].referencia, 'A-77');
  });

  test('el Corte suma solo el efectivo y cuenta los otros métodos', () async {
    await lista(fondo: '100.05');
    await recibir('50.10');
    await recibir('49.90');
    await recibir('200', metodo: MetodoDePago.tarjeta);
    await recibir('30', metodo: MetodoDePago.transferencia, referencia: 'x');
    await recibir('20.25', metodo: MetodoDePago.transferencia);

    final corte = await caja.turnos.cortar(d('200.05'));

    expect(corte.esperado, d('200.05'));
    expect(corte.diferencia, Decimal.zero);
    final turno = caja.turnos.registrada!.turno!;
    expect(turno.recibido(MetodoDePago.efectivo), (2, d('100')));
    expect(turno.recibido(MetodoDePago.tarjeta), (1, d('200')));
    expect(turno.recibido(MetodoDePago.transferencia), (2, d('50.25')));
    expect(caja.turnos.abierto, isNull);
    await expectLater(caja.turnos.cortar(d('1')), rechaza('sin_turno'));
  });

  test('un Turno abierto no se vuelve a abrir', () async {
    await lista();
    await expectLater(caja.turnos.abrir(d('5')), rechaza('turno_abierto'));
    expect(caja.turnos.abierto!.fondoInicial, d('200'));
  });

  test('la mitad es exacta y el centavo impar va hacia arriba', () {
    expect(mitad(d('3240')), d('1620'));
    expect(mitad(d('100.01')), d('50.01'));
    expect(mitad(d('0.01')), d('0.01'));
    expect(mitad(d('999999999999999.99')), d('500000000000000'));
  });

  test('cumple los ejemplos de lo que se cobra al entregar', () {
    final entregas =
        (jsonDecode(File('../ejemplos/anticipos.json').readAsStringSync())
                as Map)['entregas']
            as List;
    for (final c in entregas.cast<Map<String, dynamic>>()) {
      final e = Encargo(
        id: 'e',
        clienteId: 'c',
        anotadoEn: DateTime.utc(2027),
        lineas: [
          LineaDeEncargo(
            id: 'l',
            descripcion: 'x',
            cantidad: d('1'),
            precio: d(c['total'] as String),
            estado: EstadoDeLinea.tienda,
          ),
        ],
        devueltos: [
          AnticipoDevuelto(
            id: 'd',
            monto: -d(c['dejado'] as String),
            metodo: MetodoDePago.efectivo,
            usuario: 'Ana',
            devueltoEn: DateTime.utc(2027),
          ),
        ],
      );
      final cuenta = e.cuentaDe({'l'});
      expect(
        (cuenta.anticipo, cuenta.aCobrar),
        (d(c['anticipo'] as String), d(c['cobrar'] as String)),
        reason: '$c',
      );
    }
  });

  test('cumple los ejemplos de lo que falta', () {
    final cuentas =
        (jsonDecode(File('../ejemplos/anticipos.json').readAsStringSync())
                as Map)['cuentas']
            as List;
    for (final c in cuentas.cast<Map<String, dynamic>>()) {
      final e = Encargo(
        id: 'e',
        clienteId: 'c',
        anotadoEn: DateTime.utc(2027),
        lineas: [
          for (final l in c['lineas'] as List)
            LineaDeEncargo(
              id: 'l',
              descripcion: 'x',
              cantidad: d((l as List)[0] as String),
              precio: d(l[1] as String),
              estado: EstadoDeLinea.values.byName(l[2] as String),
            ),
        ],
        anticipos: [
          for (final a in c['anticipos'] as List)
            Anticipo(
              id: '$a',
              numero: 'C1-0001',
              monto: d(a as String),
              metodo: MetodoDePago.efectivo,
              usuario: 'Ana',
              recibidoEn: DateTime.utc(2027),
              total: Decimal.zero,
              dejado: Decimal.zero,
            ),
        ],
        ventas: [
          for (final u in c['usados'] as List? ?? [])
            Venta(
              id: '$u',
              numero: 'C1-0001',
              usuario: 'Ana',
              vendidaEn: DateTime.utc(2027),
              lineas: const [],
              pagos: const [],
              anticipoUsado: d(u as String),
            ),
        ],
        devueltos: [
          for (final m in c['devueltos'] as List? ?? [])
            AnticipoDevuelto(
              id: '$m',
              monto: d(m as String),
              metodo: MetodoDePago.efectivo,
              usuario: 'Ana',
              devueltoEn: DateTime.utc(2027),
            ),
        ],
        cancelacion: switch (c['quedarse']) {
          final String monto => Cancelacion(
            id: 'x',
            motivo: MotivoDeCancelar.yaNoLoQuiere,
            destino: DestinoDelAnticipo.quedarse,
            monto: d(monto),
            usuario: 'Ana',
            canceladoEn: DateTime.utc(2027),
          ),
          _ => null,
        },
      );
      expect(
        (e.totalPorEntregar, e.falta, e.sobra, e.quedado),
        (
          d(c['porEntregar'] as String),
          d(c['falta'] as String),
          d(c['sobra'] as String),
          d(c['quedado'] as String? ?? '0'),
        ),
        reason: c['caso'] as String,
      );
    }
  });
}
