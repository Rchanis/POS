import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 06: la Caja sube cada operación por la cola apenas hay internet.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()..guardarProducto(productoPorPieza('pan', 'Pan dulce', 1.5));
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
  });

  Future<Venta> venderPan() async {
    await motor.agregar((await motor.productos()).single);
    return motor.cobrar([Pago.efectivo(const Dinero(150))]);
  }

  test('cada Venta sube sola, en orden, sin que nadie haga nada', () async {
    await motor.abrirTurno(Dinero.cero);
    final primera = await venderPan();
    final segunda = await venderPan();

    await motor.esperarSubida();

    expect(api.recibidas.values.map((o) => o['tipo']), ['aperturaTurno', 'venta', 'venta']);
    expect(api.recibidas.keys.skip(1), [primera.id, segunda.id]);
    expect(await motor.pendientesDeSubir(), 0);
  });

  test('una sincronización mientras sube en segundo plano no manda la misma operación dos veces', () async {
    await motor.abrirTurno(Dinero.cero);
    await venderPan();

    await Future.wait([motor.sincronizar(), motor.sincronizar(), motor.esperarSubida()]);

    expect(api.vecesRecibida.values.toSet(), {1});
    expect(await motor.pendientesDeSubir(), 0);
  });

  test('al bajar, la Caja avisa cuánto le queda sin subir (para el aviso de Reportes)', () async {
    await motor.abrirTurno(Dinero.cero);
    await venderPan();

    await motor.sincronizar();

    expect(api.ultimaBajada?.queryParameters['pendientes'], '0');
  });

  test('lo que sube conserva la Venta tal como se cobró', () async {
    await motor.abrirTurno(Dinero.cero);
    final venta = await venderPan();

    await motor.esperarSubida();

    expect(api.recibidas[venta.id]!['datos'], venta.aJson());
  });

  test('sincronizar sube lo pendiente y luego baja los cambios', () async {
    api.conectada = false;
    await motor.abrirTurno(Dinero.cero);
    await venderPan();
    await motor.esperarSubida();
    expect(await motor.pendientesDeSubir(), 2);

    api.conectada = true;
    api.guardarProducto(productoPorPieza('cafe', 'Café', 5));
    await motor.sincronizar();

    expect(await motor.pendientesDeSubir(), 0);
    expect((await motor.productos()).map((p) => p.nombre), ['Pan dulce', 'Café']);
  });
}
