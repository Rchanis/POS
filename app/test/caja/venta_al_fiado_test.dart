import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 25: vender al Fiado, solo o combinado, también sin conexión, con el Saldo y su fecha.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..metodosPago.add({'nombre': 'Fiado', 'encendido': true, 'pideComprobante': false})
      ..clientes = [
        {
          'id': 'c-rosa',
          'nombre': 'Doña Rosa',
          'telefono': '55551234',
          'puedeFiar': true,
          'saldo': 150,
          'saldoAl': '2026-12-15T06:40:00-06:00',
        },
        {'id': 'c-juan', 'nombre': 'Juan', 'telefono': '44443333', 'puedeFiar': false, 'saldo': 0, 'saldoAl': null},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    api.conectada = false;
  });

  Future<ClienteCaja> cliente(String nombre) async => (await motor.buscarClientes(nombre)).single;

  test('Fiado es un método de pago y se ve el Saldo con su fecha sin conexión', () async {
    expect((await motor.metodosDePago()).map((m) => m.nombre), contains('Fiado'));
    final rosa = await cliente('rosa');
    expect(rosa.saldo.centavos, 15000);
    expect(rosa.saldoAl, DateTime.parse('2026-12-15T06:40:00-06:00'));
  });

  test('se combina con otros métodos; el Ticket guarda lo fiado y el Saldo nuevo', () async {
    motor.elegirCliente(await cliente('rosa'));

    final venta = await motor.cobrar([Pago.efectivo(const Dinero(4000)), const Pago(metodo: 'Fiado', monto: Dinero(6000))]);

    expect(venta.aJson()['cuenta'], {'saldoAnterior': 150.0, 'fiado': 60.0, 'saldoNuevo': 210.0});
    expect((await cliente('rosa')).saldo.centavos, 21000);
  });

  test('dos Ventas fiadas seguidas al mismo Cliente elegido antes suman sobre el Saldo nuevo', () async {
    final rosa = await cliente('rosa');
    motor.elegirCliente(rosa);
    await motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(10000))]);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    motor.elegirCliente(rosa);

    final segunda = await motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(10000))]);

    expect(segunda.aJson()['cuenta'], {'saldoAnterior': 250.0, 'fiado': 100.0, 'saldoNuevo': 350.0});
    expect((await cliente('rosa')).saldo.centavos, 35000);
  });

  test('sin Cliente no se fía', () async {
    await expectLater(motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(10000))]), throwsA(isA<FiadoSinCliente>()));
  });

  test('a un Cliente sin "Puede fiar" no se le fía', () async {
    motor.elegirCliente(await cliente('juan'));

    await expectLater(motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(10000))]), throwsA(isA<ClienteNoPuedeFiar>()));
  });

  test('el Fiado no da vuelto', () async {
    motor.elegirCliente(await cliente('rosa'));

    await expectLater(motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(12000))]), throwsA(isA<PagoInvalido>()));
  });
}
