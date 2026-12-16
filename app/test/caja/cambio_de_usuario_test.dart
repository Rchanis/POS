import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 19: cada Usuario entra a la Caja con su PIN; el primer inicio pide internet y después no.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;
  late DateTime ahora;

  setUp(() async {
    ahora = DateTime(2026, 12, 15, 9);
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('p1', 'Refresco', 7.5))
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
        {'id': 'u-luis', 'nombre': 'Luis', 'rol': 'Cajero', 'hashPin': Pin.hash('4821')},
        {'id': 'u-ana', 'nombre': 'Ana', 'rol': 'Cajero', 'hashPin': Pin.hash('7777')},
      ];
    motor = MotorCaja(
        api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba, ahora: () => ahora);
    await motor.sincronizar();
  });

  test('baja los Usuarios con PIN para elegir el nombre', () async {
    expect((await motor.usuariosDeLaCaja()).map((u) => u.nombre), ['Don Beto', 'Luis', 'Ana']);
  });

  test('"Cambiar Usuario" deja la Caja esperando PIN', () async {
    motor.cambiarUsuario();

    expect(motor.usuario, isNull);
    await expectLater(motor.abrirTurno(Dinero.cero), throwsA(isA<SinUsuario>()));
  });

  test('el primer inicio en esta Caja lo verifica el servidor; los siguientes, solo el PIN', () async {
    motor.cambiarUsuario();
    await motor.entrar('u-luis', '4821');
    expect(motor.usuario!.nombre, 'Luis');
    expect(api.entradas, 1);

    motor.cambiarUsuario();
    api.conectada = false;
    await motor.entrar('u-luis', '4821');

    expect(motor.usuario!.nombre, 'Luis');
    expect(api.entradas, 1);
  });

  test('sin internet, el primer inicio de un Usuario en esta Caja no se puede', () async {
    api.conectada = false;
    motor.cambiarUsuario();

    await expectLater(motor.entrar('u-ana', '7777'), throwsA(isA<PrimerInicioPideInternet>()));
    expect(motor.usuario, isNull);
  });

  test('varios Usuarios en el mismo Turno: cada Venta dice quién la hizo', () async {
    await motor.entrar('u-luis', '4821');
    await motor.abrirTurno(Dinero.cero);
    await motor.agregar((await motor.productos()).single);
    final deLuis = await motor.cobrar([Pago.efectivo(const Dinero(750))]);

    motor.cambiarUsuario();
    await motor.entrar('u-ana', '7777');
    await motor.agregar((await motor.productos()).single);
    final deAna = await motor.cobrar([Pago.efectivo(const Dinero(750))]);

    expect(deLuis.aJson()['usuarioNombre'], 'Luis');
    expect(deAna.aJson()['usuarioNombre'], 'Ana');
    expect(deAna.turnoId, deLuis.turnoId);
  });

  test('tras 5 PIN fallidos ese Usuario queda bloqueado 5 minutos en esta Caja', () async {
    await motor.entrar('u-luis', '4821');
    motor.cambiarUsuario();
    for (var i = 4; i >= 1; i--) {
      await expectLater(motor.entrar('u-luis', '0000'),
          throwsA(isA<PinIncorrecto>().having((e) => e.intentosRestantes, 'restantes', i)));
    }
    await expectLater(motor.entrar('u-luis', '0000'), throwsA(isA<UsuarioBloqueado>()));

    // Ni con el PIN bueno mientras dura el bloqueo; los demás Usuarios sí entran.
    await expectLater(motor.entrar('u-luis', '4821'), throwsA(isA<UsuarioBloqueado>()));
    await motor.entrar('u-dueno', '1990');
    motor.cambiarUsuario();

    ahora = ahora.add(const Duration(minutes: 5, seconds: 1));
    await motor.entrar('u-luis', '4821');
    expect(motor.usuario!.nombre, 'Luis');
  });

  test('un PIN equivocado en el primer inicio también cuenta como intento', () async {
    await expectLater(motor.entrar('u-ana', '0000'),
        throwsA(isA<PinIncorrecto>().having((e) => e.intentosRestantes, 'restantes', 4)));
  });

  test('si el Dueño desactiva a un Cajero, la Caja se entera al sincronizar', () async {
    await motor.entrar('u-luis', '4821');
    motor.cambiarUsuario();
    api.usuarios.removeWhere((u) => u['id'] == 'u-luis');

    await motor.sincronizar();

    expect((await motor.usuariosDeLaCaja()).map((u) => u.nombre), isNot(contains('Luis')));
    await expectLater(motor.entrar('u-luis', '4821'), throwsA(isA<PinIncorrecto>()));
  });

  test('cada Usuario cambia su propio PIN, con internet', () async {
    await motor.entrar('u-luis', '4821');

    await motor.cambiarPin('4821', '5555');

    expect(api.pinesCambiados['u-luis'], '5555');
  });

  group('ticket 20: lo que pide conexión va con la sesión de quien está en la Caja', () {
    test('al entrar, las llamadas usan la sesión de ese Usuario (con su rol)', () async {
      motor.cambiarUsuario();
      await motor.entrar('u-luis', '4821');

      expect(api.sesionEnUso!.usuarioId, 'u-luis');
      expect(api.sesionEnUso!.rol, 'Cajero');
      expect(api.sesionEnUso!.token, 'token-u-luis-1');
    });

    test('al volver a entrar sin conexión usa la sesión que guardó la primera vez', () async {
      await motor.entrar('u-luis', '4821');
      motor.cambiarUsuario();
      expect(api.sesionEnUso, isNull);

      api.conectada = false;
      await motor.entrar('u-luis', '4821');

      expect(api.sesionEnUso!.token, 'token-u-luis-1');
    });
  });
}
