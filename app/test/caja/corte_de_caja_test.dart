import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 08: Entradas y Salidas de efectivo y Corte de caja a ciegas.
void main() {
  late ApiFalsa api;
  late BaseLocalEnMemoria base;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()..guardarProducto(productoPorPieza('refresco', 'Refresco', 7.5));
    base = BaseLocalEnMemoria();
    motor = MotorCaja(api: api, base: base, dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
  });

  Future<void> vender(int refrescos, Dinero recibido) async {
    for (var i = 0; i < refrescos; i++) {
      await motor.agregar((await motor.productos()).single);
    }
    await motor.cobrar([Pago.efectivo(recibido)]);
  }

  test('Entradas y Salidas de efectivo piden Turno abierto y llevan monto y motivo', () async {
    expect(
      () => motor.registrarMovimientoEfectivo(TipoMovimiento.entrada, const Dinero(5000), 'Sencillo'),
      throwsA(isA<SinTurnoAbierto>()),
    );
    await motor.abrirTurno(Dinero.cero);

    await motor.registrarMovimientoEfectivo(TipoMovimiento.entrada, const Dinero(5000), 'Sencillo del banco');
    await motor.registrarMovimientoEfectivo(TipoMovimiento.salida, const Dinero(2000), 'Pago al repartidor');

    expect(() => motor.registrarMovimientoEfectivo(TipoMovimiento.salida, const Dinero(100), '  '),
        throwsA(isA<FaltaMotivo>()));
    expect(() => motor.registrarMovimientoEfectivo(TipoMovimiento.salida, Dinero.cero, 'x'),
        throwsA(isA<MontoInvalido>()));
  });

  test('esperado = Fondo + efectivo de Ventas neto del vuelto + Entradas − Salidas', () async {
    await motor.abrirTurno(const Dinero(10000)); // Q100
    await vender(2, const Dinero(2000)); // Q15, paga con Q20: entra Q15
    await vender(1, const Dinero(750)); // Q7.50
    await motor.registrarMovimientoEfectivo(TipoMovimiento.entrada, const Dinero(5000), 'Sencillo');
    await motor.registrarMovimientoEfectivo(TipoMovimiento.salida, const Dinero(2000), 'Repartidor');

    final corte = await motor.cortar(contado: const Dinero(15250), seQueda: const Dinero(10000));

    // 100 + 15 + 7.50 + 50 − 20 = 152.50
    expect(corte.esperado, const Dinero(15250));
    expect(corte.diferencia, Dinero.cero);
    expect(corte.resultado, ResultadoCorte.cuadra);
  });

  test('muestra el faltante o el sobrante, y la diferencia no bloquea', () async {
    await motor.abrirTurno(const Dinero(10000));
    await vender(2, const Dinero(1500));

    final faltante = await motor.cortar(contado: const Dinero(10250), seQueda: Dinero.cero);
    expect(faltante.resultado, ResultadoCorte.faltante);
    expect(faltante.diferencia, const Dinero(-1250));
    expect(await motor.turnoAbierto(), isNull);

    await motor.abrirTurno(Dinero.cero);
    final sobrante = await motor.cortar(contado: const Dinero(500), seQueda: Dinero.cero);
    expect(sobrante.resultado, ResultadoCorte.sobrante);
    expect(sobrante.diferencia, const Dinero(500));
  });

  test('lo que se queda se propone como Fondo inicial y si no coincide se anota la diferencia', () async {
    await motor.abrirTurno(const Dinero(10000));
    await motor.cortar(contado: const Dinero(10000), seQueda: const Dinero(6000));

    expect(await motor.fondoPropuesto(), const Dinero(6000));

    final turno = await motor.abrirTurno(const Dinero(5000));
    expect(turno.diferenciaFondo, const Dinero(-1000));
  });

  test('sin corte anterior no hay Fondo propuesto ni diferencia', () async {
    expect(await motor.fondoPropuesto(), isNull);
    final turno = await motor.abrirTurno(const Dinero(5000));
    expect(turno.diferenciaFondo, isNull);
  });

  test('cortar pide Turno abierto y no se puede volver a cortar el mismo Turno', () async {
    expect(() => motor.cortar(contado: Dinero.cero, seQueda: Dinero.cero), throwsA(isA<SinTurnoAbierto>()));
    await motor.abrirTurno(Dinero.cero);
    await motor.cortar(contado: Dinero.cero, seQueda: Dinero.cero);
    expect(() => motor.cortar(contado: Dinero.cero, seQueda: Dinero.cero), throwsA(isA<SinTurnoAbierto>()));
  });

  test('no se puede dejar en la Caja más de lo contado', () async {
    await motor.abrirTurno(Dinero.cero);
    expect(() => motor.cortar(contado: const Dinero(100), seQueda: const Dinero(200)), throwsA(isA<MontoInvalido>()));
  });

  test('sin conexión se abre y se corta, y apertura, movimientos y corte suben por la cola en orden', () async {
    api.conectada = false;
    final turno = await motor.abrirTurno(const Dinero(10000));
    await vender(1, const Dinero(750));
    await motor.registrarMovimientoEfectivo(TipoMovimiento.salida, const Dinero(500), 'Agua');
    final corte = await motor.cortar(contado: const Dinero(10250), seQueda: const Dinero(10000));
    await motor.esperarSubida();
    expect(await motor.pendientesDeSubir(), 4);

    api.conectada = true;
    await motor.sincronizar();

    expect(api.recibidas.values.map((o) => o['tipo']), ['aperturaTurno', 'venta', 'movimientoEfectivo', 'corteCaja']);
    final subido = api.recibidas.values.last['datos'] as Map<String, Object?>;
    expect(subido['turnoId'], turno.id);
    expect(subido['esperado'], 102.5);
    expect(subido['contado'], 102.5);
    expect(subido['diferencia'], 0.0);
    expect(subido['seQueda'], 100.0);
    expect(subido['id'], corte.id);
  });
}
