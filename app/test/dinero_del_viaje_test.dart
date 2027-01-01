import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/cancelacion.dart';
import 'package:pos/caja/dinero_del_viaje.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/revision_de_precios.dart';
import 'package:pos/caja/venta.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

Matcher rechazado(String codigo) =>
    throwsA(isA<Rechazo>().having((r) => r.codigo, 'codigo', codigo));

/// El efectivo que sale para el Viaje, sus gastos y lo que se espera ganar, en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..minimos = {'p1': d('3')}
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
  });

  tearDown(() => base.cerrar());

  /// Entra el Dueño a una Caja con Turno abierto y Q1,000 en la gaveta.
  Future<void> conTurno() async {
    await caja.usuarios();
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    await caja.turnos.abrir(d('1000'));
    await pumpEventQueue();
  }

  Future<void> sacar(String monto) async {
    await caja.turnos.sacarParaElViaje(d(monto));
    await pumpEventQueue();
  }

  Future<void> gastar(String motivo, String monto, {String? viajeId}) async {
    await caja.compras.dinero.anotarGasto(
      motivo,
      d(monto),
      viajeId: viajeId ?? caja.compras.datos!.viajeId,
    );
    await pumpEventQueue();
  }

  Future<void> comprar(String nombre, {String? precio}) {
    final cosa = caja.compras.cosas.singleWhere((c) => c.nombre == nombre);
    return caja.compras.comprar(
      cosa,
      cantidad: cosa.cantidad,
      proveedorId: null,
      precio: precio == null ? null : d(precio),
    );
  }

  Future<void> cierraOtro() async =>
      api.llego(dueno, await api.porLlegar(dueno), DateTime(2026, 12, 31));

  DineroDelViaje delAbierto() => caja.compras.dinero.delAbierto;

  Decimal enElServidor(String viaje) => api.dineroDe(viaje).efectivo;

  test('el efectivo del Viaje baja una sola vez lo que se espera', () async {
    await conTurno();
    await sacar('300.25');
    await sacar('100');

    expect(caja.turnos.abierto!.esperado, d('599.75'));
    expect(delAbierto().efectivo, d('400.25'));
    // Los gastos se pagan con ese efectivo: no restan otra vez.
    await gastar('Gasolina', '150');
    expect(caja.turnos.abierto!.esperado, d('599.75'));
    expect(enElServidor('v1'), d('400.25'));

    final corte = await caja.turnos.cortar(d('599.75'));
    expect(corte.esperado, d('599.75'));
  });

  test('sin conexión y cerrando la app, sube después del Turno y se cuenta una vez', () async {
    final carpeta = Directory.systemTemp.createTempSync('pos');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final ruta = '${carpeta.path}/caja.db';
    base.cerrar();
    base = BaseLocalSqlite.enArchivo(ruta);
    caja = Caja(api: api, base: base);
    await caja.usuarios();
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    api.conectada = false;
    await caja.turnos.abrir(d('1000'));
    await sacar('300');
    await gastar('Gasolina', '150.50');

    base.cerrar();
    base = BaseLocalSqlite.enArchivo(ruta);
    caja = Caja(api: api, base: base);
    await caja.entrar(dueno);
    expect(caja.turnos.abierto!.esperado, d('700'));
    expect(delAbierto().efectivo, d('300'));
    expect(delAbierto().gastado, d('150.50'));

    // Llega al servidor, pero se pierde la respuesta.
    api
      ..conectada = true
      ..pierdeRespuestas = true;
    await caja.sincronizar();
    api.pierdeRespuestas = false;
    await caja.sincronizar();

    expect(api.tiposSubidos.toSet().toList(), [
      'turno',
      'salida_de_efectivo',
      'gasto',
    ]);
    expect(caja.cola.hayPorSubir, isFalse);
    expect(enElServidor('v1'), d('300'));
    expect(delAbierto().efectivo, d('300'));
    expect(delAbierto().gastado, d('150.50'));
    expect(caja.turnos.abierto!.esperado, d('700'));
  });

  test('pide ser Dueño, una Caja y su Turno abierto', () async {
    await caja.entrar(dueno);
    await expectLater(sacar('1'), rechazado('sin_caja'));
    await caja.turnos.registrar();
    await expectLater(sacar('1'), rechazado('sin_turno'));
    await caja.turnos.abrir(d('50'));
    for (final malo in ['0', '-1', '1.005', '1000000000']) {
      await expectLater(sacar(malo), rechazado('datos_invalidos'));
      await expectLater(gastar('x', malo), rechazado('datos_invalidos'));
    }
    await expectLater(gastar('  ', '1'), rechazado('datos_invalidos'));

    caja.salir();
    await caja.entrar(cajero);
    await expectLater(sacar('1'), rechazado('solo_dueno'));
    expect(caja.turnos.abierto!.salidas, isEmpty);
  });

  test('sacar más de lo que debería haber no avisa nada', () async {
    await conTurno();
    await sacar('1200');

    expect(enElServidor('v1'), d('1200'));
    expect((await caja.turnos.cortar(d('0'))).esperado, d('-200'));
  });

  test('sin ver el Viaje no adivina para cuál es el dinero', () async {
    api.encendidas = {Funcion.encargos};
    await conTurno();
    await expectLater(sacar('1'), throwsA(isA<SinConexion>()));
    expect(caja.turnos.abierto!.esperado, d('1000'));
  });

  test('queda en el Viaje para el que se sacó aunque otro lo cierre', () async {
    await conTurno();
    await comprar('Silla', precio: '300');
    await pumpEventQueue();
    api.conectada = false;
    await sacar('500');
    await gastar('Comida', '60');
    api.conectada = true;
    await cierraOtro();

    await caja.sincronizar();

    expect(enElServidor('v1'), d('500'));
    expect(caja.compras.datos!.viajeId, 'v2');
    expect(delAbierto().efectivo, Decimal.zero);
    expect(delAbierto().gastos, isEmpty);
    expect(caja.turnos.abierto!.esperado, d('500'));
  });

  test(
    'una Salida que no subió se sigue viendo y contando en los dos lados',
    () async {
      await conTurno();
      api.conectada = false;
      await sacar('500');
      final op = caja.cola.de('salida_de_efectivo').single;
      api
        ..conectada = true
        ..rechazosDeCola = {op.id: 'turno_desconocido'};
      await caja.sincronizar();

      expect([for (final f in caja.turnos.fallidas) f.id], [op.id]);
      expect(delAbierto().efectivo, d('500'));
      expect(caja.turnos.abierto!.esperado, d('500'));
    },
  );

  test('un gasto se quita con conexión, también uno recién anotado', () async {
    await conTurno();
    await gastar('Gasolina', '150');
    api.conectada = false;
    await gastar('Comida', '60');
    final [gasolina, comida] = delAbierto().gastos;
    await expectLater(
      caja.compras.dinero.quitarGasto(comida.id),
      throwsA(isA<SinConexion>()),
    );
    expect(delAbierto().gastos, hasLength(2));

    api.conectada = true;
    await caja.compras.dinero.quitarGasto(comida.id);
    await pumpEventQueue();
    expect([for (final g in delAbierto().gastos) g.id], [gasolina.id]);
    expect([for (final g in api.dineroDe('v1').gastos) g.motivo], ['Gasolina']);
  });

  test('con conexión el servidor contesta en el momento', () async {
    await conTurno();
    api.encendidas = {Funcion.encargos}; // la apagaron en otro dispositivo
    await expectLater(gastar('Gasolina', '150'), rechazado('funcion_apagada'));
    expect(caja.cola.de('gasto'), isEmpty);
    api.encendidas = {Funcion.encargos, Funcion.compras};

    api.pierdeRespuestas = true;
    await gastar('Gasolina', '150');
    api.pierdeRespuestas = false;
    await caja.sincronizar();

    expect(api.dineroDe('v1').gastado, d('150'));
    expect(delAbierto().gastado, d('150'));
  });

  test('un gasto que no subió se avisa y se puede descartar', () async {
    await conTurno();
    api.conectada = false;
    await gastar('Gasolina', '150');
    final op = caja.cola.de('gasto').single;
    api
      ..conectada = true
      ..rechazosDeCola = {op.id: 'viaje_desconocido'};
    await caja.sincronizar();

    expect(delAbierto().gastos, isEmpty);
    expect(caja.compras.dinero.gastosFallidos.single.id, op.id);
    await caja.compras.dinero.quitarGasto(op.id);
    expect(caja.compras.dinero.gastosFallidos, isEmpty);
  });

  test('al Cajero solo le queda que el efectivo del Turno bajó', () async {
    await conTurno();
    await sacar('300');
    await gastar('Gasolina', '150');
    await comprar('Silla', precio: '300');

    caja.salir();
    await caja.entrar(cajero);

    expect(caja.compras.datos, isNull);
    expect(delAbierto().efectivo, Decimal.zero);
    expect(delAbierto().gastos, isEmpty);
    expect(base.listaDeCompras(cajero), isNull);
    expect(caja.turnos.abierto!.salidas.single.monto, d('300'));
    expect((await caja.turnos.cortar(d('700'))).esperado, d('700'));
  });

  test('apagar Compras a medio Turno no descuadra ni borra', () async {
    await conTurno();
    api.conectada = false;
    await sacar('300');
    await gastar('Gasolina', '150');
    api
      ..conectada = true
      ..encendidas = {Funcion.encargos};
    await caja.sincronizar();

    expect(caja.compras.datos, isNull);
    expect(delAbierto().efectivo, Decimal.zero);
    expect((await caja.turnos.cortar(d('700'))).esperado, d('700'));
    await pumpEventQueue();
    expect(api.turnos.values.single['esperado'], '700');

    await caja.cambiarFuncion(Funcion.compras, true);
    await caja.sincronizar();
    expect(delAbierto().efectivo, d('300'));
    expect(delAbierto().gastado, d('150'));
  });

  test('suma aparte Encargos, tienda y gastos, sin lo que no tiene precio', () {
    Revision cosa(String cantidad, String venta, String? pagado) => Revision(
      cantidad: d(cantidad),
      precioDeVenta: d(venta),
      pagado: pagado == null ? null : d(pagado),
    );
    final resumen = ResumenDelViaje(
      [
        (cosa('2', '342', '300.25'), false),
        (cosa('1', '900', null), false),
        (cosa('6', '58', '48'), true),
        (cosa('0.333', '10', '12'), true), // 3.33 - 4.00
      ],
      DineroDelViaje(
        gastos: [
          Gasto(
            id: 'g1',
            motivo: 'Gasolina',
            monto: d('150'),
            en: DateTime(2027),
          ),
          Gasto(
            id: 'g2',
            motivo: 'Comida',
            monto: d('60.50'),
            en: DateTime(2027),
          ),
        ],
        salidas: [Salida(id: 's1', monto: d('5000'), en: DateTime(2027))],
      ),
    );

    expect(resumen.comprado, d('892.50'));
    expect(resumen.deEncargos, d('83.50'));
    expect(resumen.deLaTienda, d('59.33'));
    expect(resumen.gastos, d('210.50'));
    expect(resumen.ganancia, d('-67.67'));
    expect(resumen.sinPrecio, 1);
  });

  test('el Viaje abierto: lo cancelado es para la tienda', () async {
    await conTurno();
    await comprar('Silla', precio: '300');
    await comprar('Arroz 10 lb', precio: '48'); // 6 a Q58.50
    await pumpEventQueue();
    expect(caja.compras.dinero.resumen.deEncargos, d('84'));
    expect(caja.compras.dinero.resumen.deLaTienda, d('63'));

    final json = api.anotados.single.aJson();
    (json['lineas'] as List).single['estado'] = 'cancelado';
    api.anotados = [Encargo.deJson(json)];
    await caja.sincronizar();

    expect(caja.compras.dinero.resumen.deEncargos, Decimal.zero);
    expect(caja.compras.dinero.resumen.deLaTienda, d('147'));
  });

  test('un Viaje anterior guarda sus cifras y acepta gastos', () async {
    await conTurno();
    await comprar('Silla', precio: '300');
    await comprar('Arroz 10 lb');
    await sacar('700');
    await caja.viaje.llego(await caja.viaje.porLlegar());
    await pumpEventQueue();

    await gastar('Parqueo', '25', viajeId: 'v1');
    final viaje = (await caja.compras.dinero.anteriores()).single;

    expect((viaje.id, viaje.cosas.length), ('v1', 2));
    expect(viaje.resumen.deEncargos, d('84'));
    expect(viaje.resumen.sinPrecio, 1);
    expect(viaje.resumen.ganancia, d('59'));
    expect(viaje.dinero.efectivo, d('700'));
    expect(delAbierto().gastos, isEmpty);

    api.conectada = false;
    await expectLater(
      caja.compras.dinero.anteriores(),
      throwsA(isA<SinConexion>()),
    );
  });

  test('lo guardado por una versión anterior se sigue leyendo', () async {
    await conTurno();
    final turno = caja.turnos.abierto!.aJson()..remove('salidas');
    final lista = caja.compras.datos!.aJson()..remove('dinero');
    expect(Turno.deJson(turno).esperado, d('1000'));
    expect(DatosDeLista.deJson(lista).dinero.gastos, isEmpty);
  });

  test(
    'al cancelar algo comprado, su ganancia pasa a la de la tienda',
    () async {
      await conTurno();
      await comprar('Silla', precio: '300');
      await pumpEventQueue();
      await caja.cancelaciones.cancelar(
        caja.encargos.lista.single,
        motivo: MotivoDeCancelar.yaNoLoQuiere,
      );

      expect(caja.compras.dinero.resumen.deEncargos, Decimal.zero);
      expect(caja.compras.dinero.resumen.deLaTienda, d('84'));
    },
  );

  test(
    'el Corte con Anticipo, entrega, Salida y devolución al cancelar',
    () async {
      api.anotados = [
        ...api.anotados,
        Encargo(
          id: 'e2',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            LineaDeEncargo(
              id: 'l2',
              descripcion: 'Mesa',
              cantidad: d('1'),
              precio: d('500'),
              estado: EstadoDeLinea.tienda,
            ),
          ],
        ),
      ];
      await conTurno();
      for (final (id, monto) in [('e1', '200'), ('e2', '150')]) {
        await caja.turnos.recibir(
          id,
          monto: d(monto),
          metodo: MetodoDePago.efectivo,
        );
      }
      await caja.entregas.entregar(
        'e2',
        lineas: {'l2'},
        pagos: [Pago(forma: FormaDePago.efectivo, monto: d('350'))],
      );
      await sacar('300');
      await caja.cancelaciones.cancelar(
        caja.encargos.lista.singleWhere((e) => e.id == 'e1'),
        motivo: MotivoDeCancelar.noSeConsiguio,
        destino: DestinoDelAnticipo.devolver,
      );

      // 1000 + 200 + 150 + 350 − 300 − 200
      final corte = await caja.turnos.cortar(d('1200'));
      expect((corte.esperado, corte.diferencia), (d('1200'), Decimal.zero));
    },
  );
}
