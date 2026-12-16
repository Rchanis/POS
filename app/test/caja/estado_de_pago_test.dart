import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 49: en Solo consulta no se vende ni se abre Turno; en gracia se vende con aviso.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()..guardarProducto(productoPorPieza('cemento', 'Cemento', 100));
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
  });

  test('en Solo consulta la Caja no abre Turno', () async {
    api.estadoDePago = 'SoloConsulta';
    await motor.sincronizar();

    await expectLater(motor.abrirTurno(Dinero.cero), throwsA(isA<NegocioEnSoloConsulta>()));
  });

  test('si pasa a Solo consulta con el Turno abierto, no cobra pero las Ventas hechas siguen subiendo', () async {
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    api.conectada = false;
    await motor.cobrar([Pago.efectivo(const Dinero(10000))]);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    api
      ..conectada = true
      ..estadoDePago = 'SoloConsulta';
    await motor.sincronizar();

    await expectLater(motor.cobrar([Pago.efectivo(const Dinero(10000))]), throwsA(isA<NegocioEnSoloConsulta>()));
    expect(await motor.pendientesDeSubir(), 0);
  });

  test('en gracia vende normal y sabe cuántos días le quedan', () async {
    api
      ..estadoDePago = 'Gracia'
      ..diasParaSoloConsulta = 4;
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));

    final venta = await motor.cobrar([Pago.efectivo(const Dinero(10000))]);
    final config = (await motor.configuracion())!;

    expect(venta.total, const Dinero(10000));
    expect((config.estadoDePago, config.diasParaSoloConsulta), (EstadoDePago.gracia, 4));
  });

  test('al pagar vuelve a vender', () async {
    api.estadoDePago = 'SoloConsulta';
    await motor.sincronizar();
    api.estadoDePago = 'Normal';
    await motor.sincronizar();

    await motor.abrirTurno(Dinero.cero);

    expect(await motor.turnoAbierto(), isNotNull);
  });
}
