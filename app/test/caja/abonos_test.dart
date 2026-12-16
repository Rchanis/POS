import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 27: Abonos a la cuenta del Cliente, Saldo a favor y el corte con lo fiado aparte.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..metodosPago.add({'nombre': 'Fiado', 'encendido': true, 'pideComprobante': false})
      ..metodosPago.add({'nombre': 'Transferencia', 'encendido': true, 'pideComprobante': false})
      ..clientes = [
        {'id': 'c-rosa', 'nombre': 'Doña Rosa', 'telefono': '55551234', 'puedeFiar': true, 'saldo': 100},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<ClienteCaja> rosa() async => (await motor.buscarClientes('rosa')).single;

  test('un Abono baja el Saldo, lleva número de la serie de la Caja y su Ticket muestra Saldo anterior y nuevo', () async {
    final abono = await motor.abonar(await rosa(), const Dinero(3000), Pago.metodoEfectivo);

    expect(abono.numero, 'C1-0001');
    expect(abono.saldoAnterior, const Dinero(10000));
    expect(abono.monto, const Dinero(3000));
    expect(abono.saldoNuevo, const Dinero(7000));
    expect((await rosa()).saldo, const Dinero(7000));
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    expect((await motor.cobrar([Pago.efectivo(const Dinero(10000))])).numero, 'C1-0002');
  });

  test('con conexión no se acepta un Abono mayor que el Saldo que tiene el servidor', () async {
    api.clientes.single['saldo'] = 20;

    await expectLater(
      motor.abonar(await rosa(), const Dinero(3000), Pago.metodoEfectivo),
      throwsA(isA<AbonoMayorQueSaldo>().having((e) => e.saldo, 'saldo', const Dinero(2000))),
    );
  });

  test('sin conexión se acepta y deja Saldo a favor, que se usa en el siguiente Fiado', () async {
    api.conectada = false;

    await motor.abonar(await rosa(), const Dinero(15000), Pago.metodoEfectivo);

    expect((await rosa()).saldo, const Dinero(-5000));
    motor.elegirCliente(await rosa());
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    final venta = await motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(10000))]);
    expect(venta.aJson()['cuenta'], {'saldoAnterior': -50.0, 'fiado': 100.0, 'saldoNuevo': 50.0});

    api.conectada = true;
    await motor.sincronizar();
    final abono = api.recibidas.values.firstWhere((o) => o['tipo'] == 'abono')['datos'] as Map<String, Object?>;
    expect(abono['clienteId'], 'c-rosa');
    expect(abono['monto'], 150.0);
  });

  test('sin Turno abierto, con monto cero o al Fiado no hay Abono', () async {
    await expectLater(motor.abonar(await rosa(), Dinero.cero, Pago.metodoEfectivo), throwsA(isA<MontoInvalido>()));
    await expectLater(motor.abonar(await rosa(), const Dinero(100), Pago.metodoFiado), throwsA(isA<PagoInvalido>()));
    await motor.cortar(contado: Dinero.cero, seQueda: Dinero.cero);
    await expectLater(motor.abonar(await rosa(), const Dinero(100), Pago.metodoEfectivo), throwsA(isA<SinTurnoAbierto>()));
  });

  test('el corte suma los Abonos en efectivo al esperado y muestra Abonos de Fiado y Vendido al Fiado aparte', () async {
    await motor.abonar(await rosa(), const Dinero(2000), Pago.metodoEfectivo);
    await motor.abonar(await rosa(), const Dinero(1000), 'Transferencia');
    motor.elegirCliente(await rosa());
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    await motor.cobrar([Pago.efectivo(const Dinero(4000)), const Pago(metodo: 'Fiado', monto: Dinero(6000))]);

    final corte = await motor.cortar(contado: const Dinero(6000), seQueda: Dinero.cero);

    expect(corte.esperado, const Dinero(6000));
    expect(corte.vendidoAlFiado, const Dinero(6000));
    expect([for (final m in corte.porMetodo) m.metodo], ['Efectivo']);
    expect({for (final a in corte.abonosDeFiado) a.metodo: a.total}, {'Efectivo': const Dinero(2000), 'Transferencia': const Dinero(1000)});
  });
}
