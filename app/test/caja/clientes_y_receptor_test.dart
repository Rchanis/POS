import 'package:flutter_test/flutter_test.dart';
import 'package:pos/api/api_pos.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 24: Clientes que bajan a la Caja, el receptor de la Venta y el aviso de NIT o CUI desde Q2,500.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('taladro', 'Taladro', 1300))
      ..clientes = [
        {'id': 'c-rosa', 'nombre': 'Doña Rosa', 'telefono': '55551234', 'nitCui': '1234567-K', 'nota': null, 'puedeFiar': false},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<void> agregarTaladros(int n) async =>
      motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(n));

  test('los Clientes bajan a la Caja y se buscan por nombre o teléfono, sin conexión', () async {
    api.conectada = false;

    expect((await motor.buscarClientes('rosa')).single.nombre, 'Doña Rosa');
    expect((await motor.buscarClientes('5555')).single.nombre, 'Doña Rosa');
  });

  test('un Cliente desactivado ya no aparece al buscar en la Caja', () async {
    api.clientes.single['activo'] = false;
    await motor.sincronizar();

    expect(await motor.buscarClientes('rosa'), isEmpty);
    expect(await motor.buscarClientes('5555'), isEmpty);
  });

  test('la Venta es a Consumidor Final por defecto', () async {
    await agregarTaladros(1);
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(130000))]);

    expect(venta.aJson()['receptor'], {'tipo': 'CF', 'documento': null, 'nombre': null});
  });

  test('se le puede poner NIT o CUI y nombre, y la siguiente Venta vuelve a CF', () async {
    await agregarTaladros(1);
    motor.ponerReceptor(const Receptor.nit('1234567-k', 'Ferretería X'));
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(130000))]);

    expect(venta.aJson()['receptor'], {'tipo': 'NIT', 'documento': '1234567-K', 'nombre': 'Ferretería X'});
    expect(motor.ventaEnCurso.receptor.esConsumidorFinal, isTrue);
  });

  test('elegir un Cliente pone su NIT y su nombre y guarda quién es', () async {
    await agregarTaladros(1);
    motor.elegirCliente((await motor.buscarClientes('rosa')).single);
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(130000))]);

    expect(venta.aJson()['receptor'], {'tipo': 'NIT', 'documento': '1234567-K', 'nombre': 'Doña Rosa'});
    expect(venta.aJson()['clienteId'], 'c-rosa');
  });

  test('desde Q2,500 a Consumidor Final avisa que hace falta NIT o CUI, sin bloquear', () async {
    await agregarTaladros(1);
    expect(motor.avisoNitOCui, isFalse);

    await agregarTaladros(1);
    expect(motor.avisoNitOCui, isTrue);
    motor.ponerReceptor(const Receptor.cui('2345678901234', 'Juan Pérez'));
    expect(motor.avisoNitOCui, isFalse);

    motor.ponerReceptor(const Receptor.consumidorFinal());
    await motor.cobrar([Pago.efectivo(const Dinero(260000))]);
  });

  test('registrar un Cliente pide conexión', () async {
    api.conectada = false;

    await expectLater(motor.registrarCliente(nombre: 'Juan', telefono: '44443333'), throwsA(isA<SinConexion>()));
  });

  test('un teléfono repetido avisa con el Cliente que ya existe', () async {
    await expectLater(
      motor.registrarCliente(nombre: 'Rosa López', telefono: '5555-1234'),
      throwsA(isA<TelefonoRepetido>().having((e) => e.existente.nombre, 'existente', 'Doña Rosa')),
    );

    final nuevo = await motor.registrarCliente(nombre: 'Rosa López', telefono: '5555-1234', aunqueSeRepita: true);

    expect(nuevo.nombre, 'Rosa López');
    expect((await motor.buscarClientes('lópez')).single.id, nuevo.id);
  });
}
