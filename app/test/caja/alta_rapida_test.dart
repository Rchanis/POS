import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 23: desde "código no registrado" se crea el Producto con nombre, precio y Unidad base, también sin conexión.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
        {'id': 'u-luis', 'nombre': 'Luis', 'rol': 'Cajero', 'hashPin': Pin.hash('4821')},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  test('el Dueño la hace sin conexión: el Producto queda agregado a la Venta y se encuentra por código', () async {
    api.conectada = false;

    await motor.altaRapida(codigo: '7501234567890', nombre: 'Silicón', precio: const Dinero(3500), unidad: Unidades.predefinidas.first);

    expect(motor.ventaEnCurso.lineas.single.descripcion, 'Silicón');
    expect(motor.ventaEnCurso.total.centavos, 3500);
    await motor.escanear('7501234567890');
    expect(motor.ventaEnCurso.total.centavos, 7000);
  });

  test('sube por la cola antes que la Venta que lo usa', () async {
    api.conectada = false;
    await motor.altaRapida(codigo: '7501234567890', nombre: 'Silicón', precio: const Dinero(3500), unidad: Unidades.predefinidas.first);
    await motor.cobrar([Pago.efectivo(const Dinero(3500))]);

    api.conectada = true;
    await motor.sincronizar();

    final tipos = [for (final o in api.recibidas.values) o['tipo']];
    expect(tipos.indexOf('altaRapida'), lessThan(tipos.lastIndexOf('venta')));
    final alta = api.recibidas.values.firstWhere((o) => o['tipo'] == 'altaRapida')['datos'] as Map<String, Object?>;
    expect(alta, containsPair('nombre', 'Silicón'));
    expect(alta, containsPair('unidadBase', 'pza'));
    expect(alta, containsPair('codigo', '7501234567890'));
  });

  test('con el ajuste apagado, el Cajero no la puede hacer', () async {
    motor.cambiarUsuario();
    await motor.entrar('u-luis', '4821');
    final autorizacion = await motor.autorizar('1990');

    await expectLater(
      motor.altaRapida(codigo: '1', nombre: 'X', precio: const Dinero(100), unidad: Unidades.predefinidas.first, autorizacion: autorizacion),
      throwsA(isA<AltaRapidaNoPermitida>()),
    );
  });

  test('con el ajuste encendido, el Cajero la hace con Autorización del Dueño', () async {
    api.altaRapidaAlVender = true;
    await motor.sincronizar();
    motor.cambiarUsuario();
    await motor.entrar('u-luis', '4821');

    await expectLater(motor.altaRapida(codigo: '1', nombre: 'X', precio: const Dinero(100), unidad: Unidades.predefinidas.first),
        throwsA(isA<AltaRapidaNoPermitida>()));
    await motor.altaRapida(
        codigo: '1', nombre: 'X', precio: const Dinero(100), unidad: Unidades.predefinidas.first, autorizacion: await motor.autorizar('1990'));

    expect(motor.ventaEnCurso.lineas.single.descripcion, 'X');
  });

  test('necesita nombre y precio', () async {
    await expectLater(motor.altaRapida(codigo: '1', nombre: ' ', precio: const Dinero(100), unidad: Unidades.predefinidas.first),
        throwsA(isA<FaltanDatos>()));
    await expectLater(motor.altaRapida(codigo: '1', nombre: 'X', precio: Dinero.cero, unidad: Unidades.predefinidas.first),
        throwsA(isA<MontoInvalido>()));
  });
}
