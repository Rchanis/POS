import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 26: el Límite de Fiado avisa o bloquea solo la parte que lo pasa; el Dueño autoriza con su PIN.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  Future<void> armar({required bool bloquea}) async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..metodosPago.add({'nombre': 'Fiado', 'encendido': true, 'pideComprobante': false})
      ..limiteFiadoBloquea = bloquea
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
      ]
      ..clientes = [
        {'id': 'c-rosa', 'nombre': 'Doña Rosa', 'telefono': '55551234', 'puedeFiar': true, 'saldo': 450, 'limiteFiado': 500},
        {'id': 'c-juan', 'nombre': 'Juan', 'telefono': '44443333', 'puedeFiar': false, 'saldo': 0},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
  }

  Future<ClienteCaja> cliente(String nombre) async => (await motor.buscarClientes(nombre)).single;
  const fiar100 = [Pago(metodo: 'Fiado', monto: Dinero(10000))];

  test('si el Negocio avisa, se fía igual y se sabe cuánto pasa del Límite', () async {
    await armar(bloquea: false);
    motor.elegirCliente(await cliente('rosa'));

    expect(motor.excesoDeLimite(const Dinero(10000)), const Dinero(5000));
    await motor.cobrar(fiar100);
  });

  test('si bloquea, solo se frena la parte fiada que pasa del Límite', () async {
    await armar(bloquea: true);
    motor.elegirCliente(await cliente('rosa'));

    await expectLater(
      motor.cobrar(fiar100),
      throwsA(isA<LimiteDeFiadoExcedido>().having((e) => e.sePuedeFiar, 'se puede fiar', const Dinero(5000))),
    );
    await motor.cobrar([const Pago(metodo: 'Fiado', monto: Dinero(5000)), Pago.efectivo(const Dinero(5000))]);
  });

  test('con Autorización del Dueño se pasa el Límite y la Venta queda marcada', () async {
    await armar(bloquea: true);
    motor.elegirCliente(await cliente('rosa'));

    final venta = await motor.cobrar(fiar100, sobreLimite: await motor.autorizar('1990'));

    expect(venta.marcas, contains('autorizada sobre el límite'));
    expect(venta.aJson()['autorizoSobreLimite'], 'u-dueno');
  });

  test('sin conexión el Límite solo avisa', () async {
    await armar(bloquea: true);
    api.conectada = false;
    await motor.sincronizar();
    motor.elegirCliente(await cliente('rosa'));

    await motor.cobrar(fiar100);
  });

  test('con Autorización del Dueño se activa "Puede fiar" en el momento, también sin conexión', () async {
    await armar(bloquea: false);
    api.conectada = false;

    await motor.activarFiado(await cliente('juan'), await motor.autorizar('1990'));

    expect((await cliente('juan')).puedeFiar, isTrue);
    motor.elegirCliente(await cliente('juan'));
    await motor.cobrar(fiar100);
    api.conectada = true;
    await motor.sincronizar();
    final tipos = [for (final o in api.recibidas.values) o['tipo']];
    expect(tipos.indexOf('activarFiado'), lessThan(tipos.lastIndexOf('venta')));
  });
}
