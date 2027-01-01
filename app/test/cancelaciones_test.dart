import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cancelacion.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/venta.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Cancelar y usar el Saldo a favor en el motor de la Caja: qué sale del Turno y qué pasa si se pierde la respuesta.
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

  Encargo encargo(
    String precio, {
    String id = 'e1',
    EstadoDeLinea estado = EstadoDeLinea.tienda,
  }) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: 'Silla',
        cantidad: d('1'),
        precio: d(precio),
        estado: estado,
      ),
    ],
  );

  Encargo leido([String id = 'e1', Caja? en]) =>
      (en ?? caja).encargos.lista.firstWhere((e) => e.id == id);

  Future<void> lista({String fondo = '0'}) async {
    api.anotados = [encargo('500'), encargo('400', id: 'e2')];
    await caja.usuarios();
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    await caja.turnos.abrir(d(fondo));
    await pumpEventQueue();
  }

  Future<void> anticipo(
    String monto, [
    MetodoDePago metodo = MetodoDePago.efectivo,
  ]) async {
    await caja.turnos.recibir('e1', monto: d(monto), metodo: metodo);
    await pumpEventQueue();
  }

  Future<bool> cancelar(
    DestinoDelAnticipo? destino, {
    bool enEfectivo = false,
    String id = 'e1',
  }) => caja.cancelaciones.cancelar(
    leido(id),
    motivo: MotivoDeCancelar.yaNoLoQuiere,
    destino: destino,
    enEfectivo: enEfectivo,
  );

  Matcher rechaza(String codigo) =>
      throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', codigo));

  Map<MetodoDePago, Decimal> devuelto(Encargo e) => {
    for (final x in e.devueltos) x.metodo: x.monto,
  };

  test('lo devuelto en efectivo resta del Turno donde se devuelve', () async {
    await lista(fondo: '200');
    await anticipo('150');
    await caja.turnos.cortar(d('350'));
    await caja.turnos.abrir(d('300'));
    await pumpEventQueue();

    expect(await cancelar(DestinoDelAnticipo.devolver), isTrue);

    expect(leido().estado, EstadoDeEncargo.cancelado);
    expect(leido().lineas.single.enExistencias, isTrue);
    expect(leido().dejado, Decimal.zero);
    final corte = await caja.turnos.cortar(d('150'));
    expect((corte.esperado, corte.diferencia), (d('150'), Decimal.zero));
  });

  test('lo que se queda la tienda no es Venta ni cambia lo esperado', () async {
    await lista();
    await anticipo('150');

    await cancelar(DestinoDelAnticipo.quedarse);

    expect(caja.turnos.abierto!.esperado, d('150'));
    expect(caja.turnos.abierto!.ventas, isEmpty);
    expect((leido().quedado, leido().dejado), (d('150'), Decimal.zero));
    expect(caja.encargos.anticiposPorEntregar, Decimal.zero);
  });

  test(
    'se devuelve como lo pagó, primero lo más nuevo, o todo en efectivo',
    () async {
      await lista(fondo: '500');
      await anticipo('100', MetodoDePago.tarjeta);
      await anticipo('50');
      expect(leido().comoLoPago, {
        MetodoDePago.efectivo: d('50'),
        MetodoDePago.tarjeta: d('100'),
      });

      await cancelar(DestinoDelAnticipo.devolver);

      expect(devuelto(leido()), {
        MetodoDePago.efectivo: d('50'),
        MetodoDePago.tarjeta: d('100'),
      });
      expect(caja.turnos.abierto!.esperado, d('500'));
      expect(caja.turnos.abierto!.devuelto(MetodoDePago.tarjeta), (
        1,
        d('100'),
      ));
    },
  );

  test(
    'pagado con tarjeta y devuelto en efectivo sale de la gaveta, si alcanza',
    () async {
      await lista(fondo: '90');
      await anticipo('100', MetodoDePago.tarjeta);
      await expectLater(
        cancelar(DestinoDelAnticipo.devolver, enEfectivo: true),
        rechaza('sin_efectivo'),
      );
      expect(leido().abierto, isTrue);
      expect(caja.cola.hayPorSubir, isFalse);

      await caja.turnos.recibir(
        'e2',
        monto: d('20'),
        metodo: MetodoDePago.efectivo,
      );
      await cancelar(DestinoDelAnticipo.devolver, enEfectivo: true);

      expect(devuelto(leido()), {MetodoDePago.efectivo: d('100')});
      expect(caja.turnos.abierto!.esperado, d('10'));
    },
  );

  test('sin conexión no se pide nada', () async {
    await lista();
    api.conectada = false;

    await expectLater(cancelar(null), throwsA(isA<SinConexion>()));

    expect(caja.cola.hayPorSubir, isFalse);
    expect(leido().abierto, isTrue);
  });

  test(
    'con Anticipo, el Cajero no puede y se le dice; sin Anticipo, sí',
    () async {
      await lista();
      await anticipo('100');
      caja.salir();
      await caja.entrar(cajero);

      await expectLater(
        cancelar(DestinoDelAnticipo.devolver),
        rechaza('cancelar_pide_dueno'),
      );
      await cancelar(null, id: 'e2');

      expect(leido().abierto, isTrue);
      expect(leido('e2').estado, EstadoDeEncargo.cancelado);
    },
  );

  test(
    'si otro lo cambió mientras se decidía, se dice y no se cancela',
    () async {
      await lista();
      await anticipo('100');
      final visto = leido();
      api.cambiarElPrecio('e1', 'l-e1', d('450'));

      await expectLater(
        caja.cancelaciones.cancelar(
          visto,
          motivo: MotivoDeCancelar.noSeConsiguio,
          destino: DestinoDelAnticipo.devolver,
        ),
        rechaza('encargo_cambio'),
      );

      expect(leido().abierto, isTrue);
      expect(caja.turnos.abierto!.esperado, d('100'));
    },
  );

  /// Se pierde la respuesta; [llego]: el servidor sí la había guardado.
  Future<void> perderRespuesta({required bool llego}) async {
    // La sincronización de antes contesta; el pedido, no.
    api.pierdeCancelaciones = !llego;
    api.pierdeRespuestas = llego;
    api.demoraDeCola = Future(() => api.conectada = false);
    expect(await cancelar(DestinoDelAnticipo.devolver), isFalse);
    api.conectada = false;
    await pumpEventQueue();
    api.pierdeRespuestas = false;
    api.demoraDeCola = null;
  }

  for (final llego in [true, false]) {
    test(
      'se perdió la respuesta (${llego ? 'sí' : 'no'} había llegado): espera, '
      'no deja cortar y se aplica una sola vez',
      () async {
        await lista();
        await anticipo('150');
        await perderRespuesta(llego: llego);

        expect(caja.cancelaciones.porConfirmar('e1'), isNotNull);
        expect(caja.turnos.abierto!.esperado, d('150'));
        await expectLater(
          caja.turnos.cortar(d('0')),
          rechaza('corte_por_confirmar'),
        );
        await expectLater(
          cancelar(DestinoDelAnticipo.devolver),
          rechaza('cambio_por_confirmar'),
        );
        await expectLater(
          caja.entregas.entregar(
            'e1',
            lineas: {'l-e1'},
            pagos: [Pago(forma: FormaDePago.efectivo, monto: d('350'))],
          ),
          rechaza('cambio_por_confirmar'),
        );

        // La app se cerró y se abre otra vez, ya con conexión.
        api
          ..conectada = true
          ..pierdeCancelaciones = false;
        final otraVez = Caja(api: api, base: base);
        await otraVez.entrar(dueno);
        await pumpEventQueue();

        expect(otraVez.cancelaciones.porConfirmar('e1'), isNull);
        expect(leido('e1', otraVez).estado, EstadoDeEncargo.cancelado);
        expect(
          api.anotados.firstWhere((e) => e.id == 'e1').devueltos,
          hasLength(1),
        );
        final corte = await otraVez.turnos.cortar(d('0'));
        expect(corte.esperado, Decimal.zero);
      },
    );
  }

  test('si al repetirla el servidor dice que no, no salió dinero y se puede quitar', () async {
    await lista();
    await anticipo('150');
    await perderRespuesta(llego: false);
    // Otro dispositivo lo canceló y se quedó el Anticipo.
    api
      ..conectada = true
      ..pierdeCancelaciones = false
      ..anotados = [
        for (final e in api.anotados)
          e.id == 'e1'
              ? e.conCancelacion(
                  Cancelacion(
                    id: 'otra',
                    motivo: MotivoDeCancelar.yaNoLoQuiere,
                    destino: DestinoDelAnticipo.quedarse,
                    monto: d('150'),
                    usuario: 'Ana',
                    canceladoEn: DateTime.utc(2027, 1, 9),
                  ),
                  const [],
                )
              : e,
      ];

    await caja.sincronizar();

    final rechazada = caja.cancelaciones.rechazadas.single;
    expect(rechazada.rechazo, 'encargo_cerrado');
    expect(caja.turnos.abierto!.esperado, d('150'));
    caja.cancelaciones.descartar(rechazada);
    expect(caja.cancelaciones.rechazadas, isEmpty);
    expect((await caja.turnos.cortar(d('150'))).diferencia, Decimal.zero);
  });

  group('Saldo a favor', () {
    Future<void> conSaldo() async {
      await lista();
      await anticipo('150');
      await cancelar(DestinoDelAnticipo.aFavor);
      await pumpEventQueue();
    }

    test(
      'baja el Saldo, no sale de la gaveta y sirve en otro Encargo',
      () async {
        await conSaldo();
        final cliente = caja.encargos.cliente('c1')!;
        expect((cliente.aFavor, cliente.puedeFiar), (d('150'), false));
        expect(caja.turnos.abierto!.esperado, d('150'));

        await expectLater(
          caja.cancelaciones.usarSaldoAFavor('e2', d('150.01')),
          rechaza('saldo_a_favor_no_alcanza'),
        );
        final usado = await caja.cancelaciones.usarSaldoAFavor('e2', d('100'));

        expect(usado!.numero, 'C1-0002');
        expect((leido('e2').dejado, leido('e2').falta), (d('100'), d('300')));
        expect(caja.encargos.cliente('c1')!.aFavor, d('50'));
        // No entró dinero: no está en el Turno ni en el Corte.
        expect(caja.turnos.abierto!.esperado, d('150'));
        expect(caja.turnos.abierto!.anticipos, hasLength(1));
      },
    );

    test('sin conexión no se usa, y un rechazo no gasta el número', () async {
      await conSaldo();
      api.conectada = false;
      await expectLater(
        caja.cancelaciones.usarSaldoAFavor('e2', d('10')),
        throwsA(isA<SinConexion>()),
      );
      api.conectada = true;
      await caja.sincronizar();
      expect(
        (await caja.cancelaciones.usarSaldoAFavor('e2', d('10')))!.numero,
        'C1-0002',
      );
    });

    test(
      'se perdió la respuesta: no se gasta dos veces y no detiene el Corte',
      () async {
        await conSaldo();
        api.pierdeRespuestas = true;
        api.demoraDeCola = Future(() => api.conectada = false);
        expect(
          await caja.cancelaciones.usarSaldoAFavor('e2', d('100')),
          isNull,
        );
        api.conectada = false;
        await pumpEventQueue();
        expect(caja.cancelaciones.porConfirmar('e2'), isNotNull);
        expect(leido('e2').dejado, Decimal.zero);
        expect((await caja.turnos.cortar(d('150'))).diferencia, Decimal.zero);

        api
          ..conectada = true
          ..pierdeRespuestas = false
          ..demoraDeCola = null;
        await caja.sincronizar();

        expect(caja.cancelaciones.porConfirmar('e2'), isNull);
        expect(leido('e2').dejado, d('100'));
        expect(caja.encargos.cliente('c1')!.aFavor, d('50'));
        expect(api.registrados.single.saldo, d('-50'));
      },
    );
  });

  test(
    'una entrega sin conexión que llega después de cancelar queda a la vista',
    () async {
      await lista();
      await anticipo('100');
      final otraBase = BaseLocalSqlite.enMemoria();
      addTearDown(otraBase.cerrar);
      final otra = Caja(api: api, base: otraBase);
      await otra.entrar(dueno);
      await otra.turnos.registrar();
      await otra.turnos.abrir(d('0'));
      await pumpEventQueue();
      api.conectada = false;
      await otra.entregas.entregar(
        'e1',
        lineas: {'l-e1'},
        pagos: [Pago(forma: FormaDePago.efectivo, monto: d('400'))],
      );
      await pumpEventQueue();
      api.conectada = true;
      await caja.sincronizar();
      await cancelar(DestinoDelAnticipo.devolver);

      await otra.sincronizar();
      await caja.sincronizar();

      // Se devolvió y también pagó la entrega: falta cobrarlo.
      expect(leido().dejado, d('-100'));
      expect(caja.encargos.porResolver.map((e) => e.id), ['e1']);
      expect(leido().cancelacion, isNotNull);
      expect(leido().lineas.single.estado, EstadoDeLinea.entregado);
      expect(leido().lineas.single.enExistencias, isTrue);
    },
  );
}
