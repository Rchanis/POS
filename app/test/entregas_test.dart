import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/entregas.dart';
import 'package:pos/caja/venta.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Entregar y cobrar en el motor de la Caja: Anticipo, vuelto, Fiado, cola sin conexión y cuadre del Corte.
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

  /// Con una línea por precio: l0, l1…
  Encargo encargo(
    List<String> precios, {
    String id = 'e1',
    EstadoDeLinea estado = EstadoDeLinea.tienda,
  }) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      for (final (i, precio) in precios.indexed)
        LineaDeEncargo(
          id: 'l$i',
          descripcion: 'Cosa $i',
          cantidad: d('1'),
          precio: d(precio),
          costoEstimado: d('777.77'),
          estado: estado,
        ),
    ],
  );

  /// El Dueño registra la Caja y entra el Cajero con su Turno abierto.
  Future<void> lista(List<String> precios, {String fondo = '0'}) async {
    api.anotados = [encargo(precios)];
    await caja.usuarios();
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    caja.salir();
    await caja.entrar(cajero);
    await caja.turnos.abrir(d(fondo));
    await pumpEventQueue();
  }

  Future<void> anticipo(String monto, {Caja? en}) async {
    await (en ?? caja).turnos.recibir(
      'e1',
      monto: d(monto),
      metodo: MetodoDePago.efectivo,
    );
    await pumpEventQueue();
  }

  Pago pago(FormaDePago forma, String monto, {String? recibido}) => Pago(
    forma: forma,
    monto: d(monto),
    recibido: recibido == null ? null : d(recibido),
  );
  Pago efectivo(String monto, {String? recibido}) =>
      pago(FormaDePago.efectivo, monto, recibido: recibido);
  Pago fiado(String monto) => pago(FormaDePago.fiado, monto);

  Future<Venta> entregar(
    List<int> lineas,
    List<Pago> pagos, {
    MetodoDePago? devolver,
    Caja? en,
  }) async {
    final venta = await (en ?? caja).entregas.entregar(
      'e1',
      lineas: {for (final i in lineas) 'l$i'},
      pagos: pagos,
      devolver: devolver,
    );
    await pumpEventQueue();
    return venta;
  }

  Encargo leido([Caja? en]) =>
      (en ?? caja).encargos.lista.firstWhere((e) => e.id == 'e1');

  Matcher rechaza(String codigo) =>
      throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', codigo));

  /// Otra Caja del mismo Negocio, con su base y su Turno.
  Future<Caja> otraCaja() async {
    final otraBase = BaseLocalSqlite.enMemoria();
    addTearDown(otraBase.cerrar);
    final otra = Caja(api: api, base: otraBase);
    await otra.entrar(dueno);
    await otra.turnos.registrar();
    await otra.turnos.abrir(d('0'));
    await pumpEventQueue();
    return otra;
  }

  test('un Anticipo de Q1,470 y una entrega de Q3,240 cobran Q1,770 y la Venta es de Q3,240', () async {
    await lista(['3240'], fondo: '200');
    await anticipo('1470');

    final venta = await entregar([0], [efectivo('1770', recibido: '1800')]);

    expect((venta.numero, venta.total), ('C1-0002', d('3240')));
    expect(
      [for (final p in venta.pagos) (p.forma, p.monto)],
      [(FormaDePago.anticipo, d('1470')), (FormaDePago.efectivo, d('1770'))],
    );
    expect(venta.vuelto, d('30'));
    expect(leido().estado, EstadoDeEncargo.entregado);
    expect((leido().dejado, leido().falta), (Decimal.zero, Decimal.zero));
    // Neto del vuelto, y el Anticipo una sola vez.
    expect(caja.turnos.abierto!.esperado, d('3440'));
    expect(api.anotados.single.ventas.single.id, venta.id);
  });

  test(
    'un Anticipo en un Turno y la entrega en otro: los dos Cortes cuadran',
    () async {
      await lista(['3240']);
      await anticipo('1470');
      final primero = await caja.turnos.cortar(d('1470'));
      await caja.turnos.abrir(d('100'));
      await entregar([0], [efectivo('1770')]);
      final segundo = await caja.turnos.cortar(d('1870'));

      expect((primero.esperado, primero.diferencia), (d('1470'), Decimal.zero));
      expect((segundo.esperado, segundo.diferencia), (d('1870'), Decimal.zero));
      expect(api.turnos.values.map((t) => t['esperado']), ['1470', '1870']);
    },
  );

  test(
    'entrega parcial: lo demás sigue abierto y el Anticipo se usa una vez',
    () async {
      await lista(['1000', '600', '400']);
      await anticipo('1200');
      final cuenta = leido().cuentaDe({'l0'});
      expect(
        (cuenta.total, cuenta.anticipo, cuenta.aCobrar, cuenta.sobra),
        (d('1000'), d('1000'), Decimal.zero, Decimal.zero),
      );

      await entregar([0], []);

      expect(leido().estado, EstadoDeEncargo.listo);
      expect((leido().dejado, leido().falta), (d('200'), d('800')));
      expect(leido().faltaPagarDeLoQueLlego, d('800'));
      await entregar([1], [pago(FormaDePago.tarjeta, '400')]);
      final ultima = await entregar([2], [efectivo('400')]);

      expect(ultima.pagos.map((p) => p.forma), [FormaDePago.efectivo]);
      expect(leido().abierto, isFalse);
      expect(caja.encargos.anticiposPorEntregar, Decimal.zero);
      expect(caja.turnos.abierto!.esperado, d('1600'));
    },
  );

  test('el resto se reparte entre varios métodos y debe cuadrar', () async {
    await lista(['500']);
    await expectLater(
      entregar([0], [efectivo('499')]),
      rechaza('pago_no_cuadra'),
    );
    await expectLater(entregar([0], []), rechaza('pago_no_cuadra'));
    await expectLater(
      entregar([0], [efectivo('250'), efectivo('250')]),
      rechaza('datos_invalidos'),
    );
    await expectLater(
      entregar([0], [efectivo('500', recibido: '400')]),
      rechaza('datos_invalidos'),
    );
    await expectLater(entregar([], []), rechaza('datos_invalidos'));

    await entregar(
      [0],
      [
        efectivo('100.50', recibido: '200'),
        pago(FormaDePago.transferencia, '399.50'),
      ],
    );

    expect(caja.turnos.abierto!.esperado, d('100.50'));
    expect(caja.turnos.abierto!.cobrado(FormaDePago.transferencia), (
      1,
      d('399.50'),
    ));
  });

  test('solo sale lo que esta Caja sabe que está en la tienda', () async {
    await lista(['500']);
    api.anotados = [
      encargo(['500'], estado: EstadoDeLinea.pendiente),
    ];
    await caja.sincronizar();

    await expectLater(
      entregar([0], [efectivo('500')]),
      rechaza('no_ha_llegado'),
    );
    api.conectada = false;
    await expectLater(
      entregar([0], [efectivo('500')]),
      rechaza('no_ha_llegado'),
    );
    expect(caja.turnos.registrada!.ultimoNumero, 0);
  });

  test('pide Turno, y lo entregado no se entrega otra vez', () async {
    await lista(['500', '1']);
    await entregar([0], [efectivo('500')]);
    await expectLater(
      entregar([0], [efectivo('500')]),
      rechaza('linea_cerrada'),
    );
    await caja.turnos.cortar(d('500'));
    await expectLater(entregar([1], [efectivo('1')]), rechaza('sin_turno'));
  });

  test('con Comprobante pedido no se cobra sin referencia ni foto', () async {
    await lista(['500']);
    api.conComprobante = {MetodoDePago.tarjeta};
    await caja.sincronizar();

    await expectLater(
      entregar([0], [pago(FormaDePago.tarjeta, '500')]),
      rechaza('falta_comprobante'),
    );
    await entregar(
      [0],
      [Pago(forma: FormaDePago.tarjeta, monto: d('500'), referencia: 'A-77')],
    );

    expect(leido().ventas.single.pagos.single.referencia, 'A-77');
  });

  group('lo que sobra al cerrar', () {
    test(
      'se dice cuánto, se devuelve en efectivo y resta del esperado',
      () async {
        await lista(['500', '300']);
        await anticipo('700');
        api.cambiarElPrecio('e1', 'l0', d('350'));
        await caja.sincronizar();
        // Con algo abierto todavía no sobra: se usa en lo que falta.
        expect(leido().cuentaDe({'l0'}).sobra, Decimal.zero);
        expect(leido().cuentaDe({'l0', 'l1'}).sobra, d('50'));

        await entregar([0, 1], [], devolver: MetodoDePago.efectivo);

        expect((leido().sobra, leido().dejado), (Decimal.zero, Decimal.zero));
        expect(leido().devueltos.single.monto, d('50'));
        final corte = await caja.turnos.cortar(d('650'));
        expect(corte.esperado, d('650'));
        expect(api.anotados.single.devueltos.single.monto, d('50'));
      },
    );

    test(
      'el Corte suma Anticipo, entrega, devolución y Salida, una vez cada uno',
      () async {
        api.encendidas = {Funcion.encargos, Funcion.compras};
        await lista(['500', '300'], fondo: '100');
        await entregar([0], [efectivo('500', recibido: '600')]);
        await anticipo('300');
        api.cambiarElPrecio('e1', 'l1', d('250'));
        await caja.sincronizar();
        await entregar([1], [], devolver: MetodoDePago.efectivo);
        caja.salir();
        await caja.entrar(dueno);
        await caja.turnos.sacarParaElViaje(d('400.50'));
        await pumpEventQueue();

        final corte = await caja.turnos.cortar(d('449.50'));
        await pumpEventQueue();

        // 100 + 500 + 300 − 50 − 400.50
        expect((corte.esperado, corte.diferencia), (d('449.5'), Decimal.zero));
        expect(d(api.turnos.values.single['esperado'] as String), d('449.5'));
      },
    );

    test(
      'sin ese efectivo en la Caja no: va por otro método o queda pendiente',
      () async {
        await lista(['500']);
        await anticipo('500');
        await caja.turnos.cortar(d('500'));
        await caja.turnos.abrir(d('20'));
        api.cambiarElPrecio('e1', 'l0', d('420'));
        await caja.sincronizar();

        await expectLater(
          entregar([0], [], devolver: MetodoDePago.efectivo),
          rechaza('sin_efectivo'),
        );
        await entregar([0], []);
        expect(leido().abierto, isFalse);
        expect(
          (leido().sobra, caja.encargos.anticiposDeMas),
          (d('80'), d('80')),
        );

        await expectLater(
          caja.entregas.devolver('e1', MetodoDePago.efectivo),
          rechaza('sin_efectivo'),
        );
        await caja.entregas.devolver('e1', MetodoDePago.transferencia);
        await pumpEventQueue();

        expect(leido().sobra, Decimal.zero);
        expect(caja.turnos.abierto!.esperado, d('20'));
        await expectLater(
          caja.entregas.devolver('e1', MetodoDePago.transferencia),
          rechaza('devolucion_de_mas'),
        );
      },
    );

    test(
      'si el servidor no acepta la devolución, el Turno queda como estaba',
      () async {
        await lista(['500']);
        await anticipo('500');
        api.cambiarElPrecio('e1', 'l0', d('420'));
        await caja.sincronizar();
        await entregar([0], []);
        api.anotados = [
          api.anotados.single.conMovimientos(
            devueltos: [
              AnticipoDevuelto(
                id: 'otro',
                monto: d('80'),
                metodo: MetodoDePago.efectivo,
                usuario: 'Ana',
                devueltoEn: DateTime.utc(2027),
              ),
            ],
          ),
        ];

        await expectLater(
          caja.entregas.devolver('e1', MetodoDePago.efectivo),
          rechaza('devolucion_de_mas'),
        );

        expect(caja.turnos.abierto!.esperado, d('500'));
        expect(base.cola('n1'), isEmpty);
      },
    );
  });

  group('sin conexión', () {
    test('entregar, cerrar la app, volver a abrir, subir y cortar', () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      base.cerrar();
      base = BaseLocalSqlite.enArchivo(ruta);
      caja = Caja(api: api, base: base);
      await lista(['3240', '100'], fondo: '50');
      Future<void> reabrir() async {
        base.cerrar();
        base = BaseLocalSqlite.enArchivo(ruta);
        caja = Caja(api: api, base: base);
        await caja.entrar(cajero);
      }

      api.conectada = false;
      await anticipo('1470');
      final venta = await entregar([0], [efectivo('1770', recibido: '2000')]);
      await reabrir();

      expect(venta.numero, 'C1-0002');
      expect(leido().lineas.map((l) => l.estado), [
        EstadoDeLinea.entregado,
        EstadoDeLinea.tienda,
      ]);
      expect(leido().ventas.single.porSubir, isNotNull);
      expect((leido().dejado, leido().falta), (Decimal.zero, d('100')));
      await expectLater(
        entregar([0], [efectivo('3240')]),
        rechaza('linea_cerrada'),
      );
      final corte = await caja.turnos.cortar(d('3290'));
      expect(corte.diferencia, Decimal.zero);
      await reabrir();
      expect(api.anotados.single.ventas, isEmpty);

      api.conectada = true;
      await caja.sincronizar();
      await caja.sincronizar();

      expect(api.tiposSubidos, ['turno', 'anticipo', 'venta', 'corte']);
      expect(base.cola('n1'), isEmpty);
      final subida = api.anotados.single.ventas.single;
      expect((subida.total, subida.anticipoUsado), (d('3240'), d('1470')));
      expect(leido().ventas.single.porSubir, isNull);
      expect(leido().dejado, Decimal.zero);
      expect(api.turnos.values.single['esperado'], '3290');
    });

    test(
      'un precio que cambió en otro dispositivo no cambia lo que ya pagó',
      () async {
        await lista(['500']);
        api.conectada = false;
        await entregar([0], [efectivo('500')]);
        api
          ..conectada = true
          ..cambiarElPrecio('e1', 'l0', d('550'));

        await caja.sincronizar();

        expect(leido().ventas.single.total, d('500'));
        expect((leido().falta, leido().sobra), (Decimal.zero, Decimal.zero));
      },
    );

    test(
      'dos Cajas entregan lo mismo: quedan las dos y se ve lo cobrado de más',
      () async {
        await lista(['3240']);
        await anticipo('1470');
        final otra = await otraCaja();
        api.conectada = false;
        await entregar([0], [efectivo('1770')]);
        await entregar([0], [efectivo('1770')], en: otra);

        api.conectada = true;
        await caja.sincronizar();
        await otra.sincronizar();
        await caja.sincronizar();

        for (final c in [caja, otra]) {
          expect(leido(c).ventas.map((v) => (v.numero, v.repetida)), [
            ('C1-0002', false),
            ('C2-0001', true),
          ]);
          expect(leido(c).sobra, d('1770'));
          expect(c.encargos.porResolver.single.id, 'e1');
        }
        // Cada gaveta cuenta lo que de verdad recibió.
        expect(caja.turnos.abierto!.esperado, d('3240'));
        expect(otra.turnos.abierto!.esperado, d('1770'));
        await otra.entregas.devolver('e1', MetodoDePago.efectivo);
        expect(otra.turnos.abierto!.esperado, Decimal.zero);
        expect(otra.encargos.porResolver, isEmpty);
      },
    );

    test(
      'dos Cajas usan el mismo Anticipo: falta cobrarlo y se puede cobrar',
      () async {
        await lista(['1000', '1000']);
        await anticipo('1000');
        final otra = await otraCaja();
        api.conectada = false;
        await entregar([0], []);
        await entregar([1], [], en: otra);

        api.conectada = true;
        await caja.sincronizar();
        await otra.sincronizar();
        await caja.sincronizar();

        expect((leido().abierto, leido().falta), (false, d('1000')));
        expect(caja.encargos.porResolver.single.id, 'e1');
        expect(caja.encargos.anticiposPorEntregar, Decimal.zero);
        await anticipo('1000');
        expect(caja.encargos.porResolver, isEmpty);
      },
    );

    test(
      'lo que sube al reabrir la app no se olvida si se va la red',
      () async {
        final carpeta = Directory.systemTemp.createTempSync('pos');
        addTearDown(() => carpeta.deleteSync(recursive: true));
        final ruta = '${carpeta.path}/caja.db';
        base.cerrar();
        base = BaseLocalSqlite.enArchivo(ruta);
        caja = Caja(api: api, base: base);
        await lista(['500']);
        api.conectada = false;
        await entregar([0], [efectivo('500')]);
        base.cerrar();

        base = BaseLocalSqlite.enArchivo(ruta);
        caja = Caja(api: api, base: base);
        api.conectada = true;
        await caja.entrar(cajero);
        await pumpEventQueue();
        expect(base.cola('n1'), isEmpty);
        api.conectada = false;
        caja.salir();
        await caja.entrar(dueno);

        expect(leido().abierto, isFalse);
        expect(leido().ventas.single.total, d('500'));
      },
    );

    test('con una entrega sin subir, el Anticipo va detrás y dice bien lo que falta', () async {
      await lista(['500', '300']);
      api.conectada = false;
      final venta = await entregar([0], [efectivo('500')]);
      api
        ..conectada = true
        ..fallas = {venta.id};
      await caja.sincronizar();

      final recibido = await caja.turnos.recibir(
        'e1',
        monto: d('100'),
        metodo: MetodoDePago.efectivo,
      );

      expect((recibido.total, recibido.dejado), (d('300'), d('100')));
      expect(leido().falta, d('200'));
    });

    test('lo entregado se ve con el otro Usuario de la Caja', () async {
      await lista(['500']);
      await entregar([0], [efectivo('500')]);
      api.conectada = false;
      caja.salir();
      await caja.entrar(dueno);

      expect(leido().ventas.single.total, d('500'));
      expect(leido().abierto, isFalse);
      expect(leido().lineas.single.costoEstimado, d('777.77'));
    });

    test(
      'un Encargo con algo por subir se entrega por la cola, en orden',
      () async {
        await lista(['500']);
        api.conectada = false;
        await anticipo('200');
        api
          ..conectada = true
          ..fallas = {base.cola('n1').single.id};
        await caja.sincronizar(); // el Anticipo no sube todavía
        await entregar([0], [efectivo('300')]);

        expect(api.anotados.single.ventas.single.anticipoUsado, d('200'));
        expect(leido().dejado, Decimal.zero);
        api.fallas = {};
        await caja.sincronizar();
        expect(api.anotados.single.dejado, Decimal.zero);
        expect(base.cola('n1'), isEmpty);
      },
    );
  });

  group('lo que no acepta el servidor', () {
    test('con conexión no queda nada y el número se vuelve a usar', () async {
      await lista(['500']);
      api.cambiarElPrecio('e1', 'l0', d('550')); // no ha bajado

      await expectLater(
        entregar([0], [efectivo('500')]),
        rechaza('entrega_cambio'),
      );

      expect(leido().abierto, isTrue);
      expect(caja.turnos.abierto!.esperado, Decimal.zero);
      expect(base.cola('n1'), isEmpty);
      await caja.sincronizar();
      expect((await entregar([0], [efectivo('550')])).numero, 'C1-0001');
    });

    test('si quien cobró ya salió, sube como algo ya hecho', () async {
      await lista(['500']);
      api.cambiarElPrecio('e1', 'l0', d('550'));
      final lenta = Completer<void>();
      api.demoraDeVenta = lenta.future;
      final guardando = entregar([0], [efectivo('500')]);
      await pumpEventQueue();
      caja.salir();
      lenta.complete();
      await guardando;
      await caja.entrar(dueno);

      expect(leido().ventas.single.total, d('500'));
      expect(caja.turnos.abierto!.esperado, d('500'));
    });

    test(
      'lo que subió sin conexión y falló queda a la vista y no se descarta',
      () async {
        await lista(['500']);
        api.conectada = false;
        final venta = await entregar([0], [efectivo('500')]);
        api
          ..conectada = true
          ..rechazosDeCola[venta.id] = 'numero_repetido';
        await caja.sincronizar();

        expect(caja.turnos.fallidas.single.tipo, 'venta');
        expect(leido().ventas.single.porSubir!.rechazo, 'numero_repetido');
        expect(leido().abierto, isFalse);
        expect(caja.turnos.abierto!.esperado, d('500'));
      },
    );

    test(
      'si se pierde la respuesta no se entrega ni se cobra dos veces',
      () async {
        await lista(['500']);
        api.pierdeRespuestas = true;
        await entregar([0], [efectivo('500')]);
        api.pierdeRespuestas = false;
        await caja.sincronizar();

        expect(api.anotados.single.ventas, hasLength(1));
        expect(leido().ventas, hasLength(1));
        expect(caja.turnos.abierto!.esperado, d('500'));
      },
    );
  });

  group('Fiado', () {
    Cliente cliente([Caja? en]) => (en ?? caja).encargos.cliente('c1')!;

    Future<void> puedeFiar({String? limite, bool bloquea = false}) async {
      api
        ..ponerFiado('c1', true, limite == null ? null : d(limite))
        ..limiteBloquea = bloquea;
      await caja.sincronizar();
    }

    test('solo si el Cliente "Puede fiar", y solo el resto', () async {
      await lista(['500']);
      await anticipo('100');
      await expectLater(
        entregar([0], [fiado('400')]),
        rechaza('no_puede_fiar'),
      );
      await puedeFiar();
      await expectLater(
        entregar([0], [fiado('500')]),
        rechaza('pago_no_cuadra'),
      );

      final venta = await entregar([0], [efectivo('150'), fiado('250')]);

      expect(venta.saldoNuevo, d('250'));
      expect(cliente().saldo, d('250'));
      expect(caja.turnos.abierto!.esperado, d('250'));
      expect(caja.turnos.abierto!.cobrado(FormaDePago.fiado), (1, d('250')));
    });

    test('el Dueño decide quién puede y el Límite', () async {
      await lista(['500']);
      await expectLater(
        caja.entregas.cambiarFiado('c1', puedeFiar: true),
        rechaza('solo_dueno'),
      );
      caja.salir();
      await caja.entrar(dueno);
      await caja.entregas.cambiarFiado('c1', puedeFiar: true, limite: d('300'));
      await caja.cambiarLimiteBloquea(true);

      expect((cliente().puedeFiar, cliente().limite), (true, d('300')));
      expect(caja.configuracion!.limiteBloquea, isTrue);
      expect(caja.configuracion!.funciones, {Funcion.encargos});
    });

    test('cumple los ejemplos del Límite', () {
      final ejemplos =
          jsonDecode(File('../ejemplos/fiado.json').readAsStringSync()) as Map;
      for (final e in (ejemplos['limites'] as List).cast<Map>()) {
        final limite = e['limite'] as String?;
        final cliente = Cliente(
          id: 'c',
          nombre: 'x',
          telefono: '5',
          limite: limite == null ? null : d(limite),
          saldo: d(e['saldo'] as String),
        );
        expect(
          cliente.pasaDelLimite(d(e['fiar'] as String)),
          e['pasa'],
          reason: '$e',
        );
      }
    });

    test('al bloquear se frena solo lo que pasa del Límite', () async {
      await lista(['500']);
      await puedeFiar(limite: '300', bloquea: true);

      expect(
        caja.entregas.revisarFiado(cliente(), d('300')),
        AvisoDeFiado.ninguno,
      );
      expect(
        caja.entregas.revisarFiado(cliente(), d('300.01')),
        AvisoDeFiado.bloqueado,
      );
      await expectLater(
        entregar([0], [fiado('500')]),
        rechaza('sobre_el_limite'),
      );
      await entregar([0], [efectivo('200'), fiado('300')]);
      expect(cliente().saldo, d('300'));
    });

    test('en avisar deja pasar y lo dice', () async {
      await lista(['500']);
      await puedeFiar(limite: '300');

      expect(
        caja.entregas.revisarFiado(cliente(), d('500')),
        AvisoDeFiado.avisa,
      );
      await entregar([0], [fiado('500')]);
      expect(caja.entregas.sobreSuLimite.single.saldo, d('500'));
    });

    test(
      'sin conexión usa el Saldo que conoce y el Límite solo avisa',
      () async {
        await lista(['300', '200']);
        await puedeFiar(limite: '300', bloquea: true);
        api.conectada = false;
        await caja.sincronizar();

        await entregar([0], [fiado('300')]);
        expect(cliente().saldo, d('300'));
        expect(cliente().saldoEn, isNotNull);
        expect(
          caja.entregas.revisarFiado(cliente(), d('200')),
          AvisoDeFiado.avisa,
        );
        final segunda = await entregar([1], [fiado('200')]);
        expect(segunda.saldoNuevo, d('500'));

        api.conectada = true;
        await caja.sincronizar();
        expect(cliente().saldo, d('500'));
        expect(api.registrados.single.saldo, d('500'));
      },
    );

    test('lo fiado dos veces por dos Cajas se debe una sola vez', () async {
      await lista(['500']);
      await puedeFiar();
      final otra = await otraCaja();
      api.conectada = false;
      await entregar([0], [fiado('500')]);
      await entregar([0], [fiado('500')], en: otra);
      api.conectada = true;
      await caja.sincronizar();
      await otra.sincronizar();

      expect(cliente(otra).saldo, d('500'));
      expect(leido(otra).ventas.last.repetida, isTrue);
      expect(leido(otra).sobra, Decimal.zero);
    });
  });

  test('en la cola va un solo Turno y una sola serie para todo', () async {
    await lista(['500', '100']);
    api.conectada = false;
    await anticipo('50');
    final uno = await entregar([0], [efectivo('450')]);
    final dos = await entregar([1], [efectivo('100')]);

    expect([uno.numero, dos.numero], ['C1-0002', 'C1-0003']);
    expect(
      [for (final op in base.cola('n1')) op.tipo],
      ['anticipo', 'venta', 'venta'],
    );
    expect(
      base.cola('n1').every((OperacionPendiente op) => op.rechazo == null),
      isTrue,
    );
  });
}
