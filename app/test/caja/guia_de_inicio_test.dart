import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 38: no se vende en ningún dispositivo mientras a la Guía de inicio le falte un paso obligatorio.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()..guardarProducto(productoPorPieza('cemento', 'Cemento', 100));
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
  });

  Future<void> armarVenta() async {
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
  }

  test('con la guía pendiente la Caja no cobra', () async {
    api.guiaPendiente = true;
    await armarVenta();

    await expectLater(motor.cobrar([Pago.efectivo(const Dinero(10000))]), throwsA(isA<GuiaPendiente>()));
  });

  test('al terminar la guía, la Caja se entera al sincronizar y ya cobra', () async {
    api.guiaPendiente = true;
    await armarVenta();
    api.guiaPendiente = false;
    await motor.sincronizar();

    final venta = await motor.cobrar([Pago.efectivo(const Dinero(10000))]);

    expect(venta.total, const Dinero(10000));
  });
}
