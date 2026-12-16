import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 21: el Cajero cambia el precio o da un descuento con el PIN de un Dueño, en la misma Caja y sin conexión.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;
  late DateTime ahora;

  setUp(() async {
    ahora = DateTime(2026, 12, 15, 9);
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('martillo', 'Martillo', 85))
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
        {'id': 'u-luis', 'nombre': 'Luis', 'rol': 'Cajero', 'hashPin': Pin.hash('4821')},
      ];
    motor = MotorCaja(
        api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba, ahora: () => ahora);
    await motor.sincronizar();
    motor.cambiarUsuario();
    await motor.entrar('u-luis', '4821');
    await motor.abrirTurno(Dinero.cero);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(2));
    api.conectada = false;
  });

  Future<Map<String, Object?>> lineaCobrada() async {
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(100000))]);
    return (venta.aJson()['lineas'] as List<Object?>).single as Map<String, Object?>;
  }

  test('el PIN de un Dueño autoriza sin cambiar de Usuario, sin conexión', () async {
    final autorizacion = await motor.autorizar('1990');

    expect(autorizacion.nombre, 'Don Beto');
    expect(motor.usuario!.nombre, 'Luis');
  });

  test('un PIN de Cajero no autoriza', () async {
    await expectLater(motor.autorizar('4821'), throwsA(isA<PinIncorrecto>()));
  });

  test('cambiar el precio guarda el de lista, el cobrado y quién autorizó', () async {
    motor.cambiarPrecio(0, const Dinero(8000), await motor.autorizar('1990'));

    expect(motor.ventaEnCurso.total.centavos, 16000);
    final linea = await lineaCobrada();
    expect(linea['precioLista'], 85.0);
    expect(linea['precioCobrado'], 80.0);
    expect(linea['total'], 160.0);
    expect(linea['autorizadoPor'], 'u-dueno');
  });

  test('un descuento en quetzales baja el total de la línea y queda registrado', () async {
    motor.darDescuento(0, const Dinero(1000), await motor.autorizar('1990'));

    expect(motor.ventaEnCurso.total.centavos, 16000);
    final linea = await lineaCobrada();
    expect(linea['precioCobrado'], 85.0);
    expect(linea['descuento'], 10.0);
    expect(linea['total'], 160.0);
    expect(linea['autorizadoPor'], 'u-dueno');
  });

  test('el descuento no puede pasar del total de la línea ni el precio ser cero', () async {
    final autorizacion = await motor.autorizar('1990');

    expect(() => motor.darDescuento(0, const Dinero(17001), autorizacion), throwsA(isA<MontoInvalido>()));
    expect(() => motor.cambiarPrecio(0, Dinero.cero, autorizacion), throwsA(isA<MontoInvalido>()));
  });

  test('si el que está en la Caja es Dueño, se autoriza solo', () async {
    api.conectada = true;
    motor.cambiarUsuario();
    await motor.entrar('u-dueno', '1990');

    expect(motor.autorizacionPropia!.duenoId, 'u-dueno');
    expect(motor.autorizacionPropia!.nombre, 'Don Beto');
  });

  test('el Cajero no tiene autorización propia', () {
    expect(motor.autorizacionPropia, isNull);
  });

  test('5 PIN equivocados bloquean las Autorizaciones 5 minutos en esta Caja', () async {
    for (var i = 0; i < 4; i++) {
      await expectLater(motor.autorizar('0000'), throwsA(isA<PinIncorrecto>()));
    }
    await expectLater(motor.autorizar('0000'), throwsA(isA<UsuarioBloqueado>()));
    await expectLater(motor.autorizar('1990'), throwsA(isA<UsuarioBloqueado>()));

    ahora = ahora.add(const Duration(minutes: 6));
    expect((await motor.autorizar('1990')).nombre, 'Don Beto');
  });
}
