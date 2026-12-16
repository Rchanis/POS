import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 07: vender sin conexión, sin límite de tiempo.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;
  late DateTime ahora;

  setUp(() async {
    ahora = DateTime.utc(2026, 12, 15, 14);
    api = ApiFalsa()..guardarProducto(productoPorPieza('pan', 'Pan dulce', 1.5));
    motor = MotorCaja(
      api: api,
      base: BaseLocalEnMemoria(),
      dispositivo: api.dispositivo,
      usuario: duenoDePrueba,
      ahora: () => ahora,
    );
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.esperarSubida();
  });

  Future<Venta> venderPan() async {
    await motor.agregar((await motor.productos()).single);
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(150))]);
    await motor.esperarSubida();
    return venta;
  }

  test('sin conexión se vende y cada Venta queda en la cola', () async {
    api.conectada = false;

    final ventas = [for (var i = 0; i < 3; i++) await venderPan()];

    expect(ventas.map((v) => v.numero), ['C1-0001', 'C1-0002', 'C1-0003']);
    expect(await motor.pendientesDeSubir(), 3);
    expect(api.recibidas.keys, isNot(contains(ventas.first.id)));
  });

  test('al volver la conexión la cola sube sola y queda vacía', () async {
    api.conectada = false;
    await venderPan();
    await venderPan();

    api.conectada = true;
    await venderPan(); // La siguiente operación dispara la subida de todo lo pendiente.

    expect(await motor.pendientesDeSubir(), 0);
    expect(api.recibidas.values.where((o) => o['tipo'] == 'venta'), hasLength(3));
  });

  test('si la subida falla a medias, reintentar no duplica', () async {
    api.conectada = false;
    final primera = await venderPan();
    final segunda = await venderPan();
    api.conectada = true;

    // El servidor guarda el lote pero la respuesta se pierde.
    api.fallarAlResponderSubida = true;
    expect((await motor.sincronizar()).conectado, isFalse);
    expect(await motor.pendientesDeSubir(), 2);

    await motor.sincronizar();

    expect(await motor.pendientesDeSubir(), 0);
    expect(api.recibidas.keys.where((id) => id == primera.id || id == segunda.id), hasLength(2));
    expect(api.subidas, greaterThanOrEqualTo(2));
  });

  test('a las 24 h sin sincronizar avisa cuántas Ventas faltan por subir', () async {
    api.conectada = false;
    await venderPan();
    await venderPan();

    ahora = ahora.add(const Duration(hours: 23, minutes: 59));
    expect(await motor.avisoSinSincronizar(), isNull);

    ahora = ahora.add(const Duration(minutes: 1));
    expect(await motor.avisoSinSincronizar(), 2);

    api.conectada = true;
    await motor.sincronizar();
    expect(await motor.avisoSinSincronizar(), isNull);
  });

  test('las horas del aviso son un parámetro', () async {
    api.conectada = false;
    await venderPan();
    ahora = ahora.add(const Duration(hours: 2));

    expect(await motor.avisoSinSincronizar(despues: const Duration(hours: 1)), 1);
  });

  test('sin nada pendiente no hay aviso aunque pase el tiempo', () async {
    api.conectada = false;
    ahora = ahora.add(const Duration(days: 3));

    expect(await motor.avisoSinSincronizar(), isNull);
  });
}
