import 'package:flutter_test/flutter_test.dart';
import 'package:pos/api/api_pos.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 30: Devolución por línea y Cantidad; el dinero sale del Turno abierto de esta Caja.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;
  var hoy = DateTime.utc(2026, 12, 16, 15);

  setUp(() async {
    hoy = DateTime.utc(2026, 12, 16, 15);
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba, ahora: () => hoy);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<Venta> venderTres() async {
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(3));
    return motor.cobrar([Pago.efectivo(const Dinero(30000))]);
  }

  test('se devuelve por línea y Cantidad; el dinero en efectivo resta al esperado y sale en "Devoluciones"', () async {
    final venta = await venderTres();

    final devolucion = await motor.devolver(
      venta,
      [LineaADevolver(indice: 0, cantidad: Cantidad.entera(1), destino: DestinoDevolucion.existencias)],
      Pago.metodoEfectivo,
      await motor.autorizar('1990'),
    );

    expect(devolucion.monto, const Dinero(10000));
    expect(devolucion.ventaNumero, 'C1-0001');
    expect(api.devoluciones.single['lineas'], [
      {'indice': 0, 'cantidad': 1.0, 'destino': 'existencias'},
    ]);
    final corte = await motor.cortar(contado: const Dinero(20000), seQueda: Dinero.cero);
    expect(corte.esperado, const Dinero(20000));
    expect({for (final d in corte.devoluciones) d.metodo: d.total}, {'Efectivo': const Dinero(10000)});
  });

  test('pide conexión y Turno abierto', () async {
    final venta = await venderTres();
    api.conectada = false;
    final autorizacion = await motor.autorizar('1990');
    final linea = [LineaADevolver(indice: 0, cantidad: Cantidad.entera(1), destino: DestinoDevolucion.merma)];

    await expectLater(motor.devolver(venta, linea, Pago.metodoEfectivo, autorizacion), throwsA(isA<SinConexion>()));
    api.conectada = true;
    await motor.cortar(contado: const Dinero(30000), seQueda: Dinero.cero);
    await expectLater(motor.devolver(venta, linea, Pago.metodoEfectivo, autorizacion), throwsA(isA<SinTurnoAbierto>()));
  });

  test('ticket 31: una Venta mixta devuelta resta primero lo fiado y el corte cuadra con el efectivo que salió', () async {
    api
      ..metodosPago.add({'nombre': 'Fiado', 'encendido': true, 'pideComprobante': false})
      ..clientes = [
        {'id': 'c-rosa', 'nombre': 'Doña Rosa', 'telefono': '55551234', 'puedeFiar': true, 'saldo': 0},
      ];
    await motor.sincronizar();
    motor.elegirCliente((await motor.buscarClientes('rosa')).single);
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(4000)), const Pago(metodo: 'Fiado', monto: Dinero(6000))]);

    final devolucion = await motor.devolver(
      venta,
      [LineaADevolver(indice: 0, cantidad: Cantidad.entera(1), destino: DestinoDevolucion.existencias)],
      Pago.metodoEfectivo,
      await motor.autorizar('1990'),
    );

    expect(devolucion.dinero, const Dinero(4000));
    final corte = await motor.cortar(contado: Dinero.cero, seQueda: Dinero.cero);
    expect(corte.esperado, Dinero.cero);
    expect(corte.resultado.name, 'cuadra');
  });

  test('avisa, sin bloquear, si la Venta tiene más días que el parámetro', () async {
    final venta = await venderTres();

    expect(await motor.devolucionTardia(venta), isFalse);
    hoy = hoy.add(const Duration(days: 31));
    expect(await motor.devolucionTardia(venta), isTrue);
  });
}