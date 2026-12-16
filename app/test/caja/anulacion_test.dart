import 'package:flutter_test/flutter_test.dart';
import 'package:pos/api/api_pos.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 29: anular una Venta entera, con conexión, motivo y Autorización del Dueño.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(const Dinero(10000));
  });

  Future<Venta> vender() async {
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    return motor.cobrar([Pago.efectivo(const Dinero(10000))]);
  }

  test('con motivo y Autorización queda "anulada", no cuenta en el esperado y su número no se reutiliza', () async {
    final venta = await vender();

    final anulada = await motor.anular(venta, 'Se equivocó de producto', await motor.autorizar('1990'));

    expect(anulada.estado, 'anulada');
    expect(api.anulaciones.single, {'ventaId': venta.id, 'motivo': 'Se equivocó de producto', 'autorizadoPor': 'u-dueno'});
    expect((await motor.ventasDelTurno()).single.estado, 'anulada');
    expect((await vender()).numero, 'C1-0002');
    final corte = await motor.cortar(contado: const Dinero(20000), seQueda: Dinero.cero);
    expect(corte.esperado, const Dinero(20000));
  });

  test('si la Venta estaba facturada, la Anulación avisa que hay que anular la FEL', () async {
    final venta = await vender();
    final otra = await vender();
    api.facturadas[venta.id] = 'anularFel';

    final anulada = await motor.anular(venta, 'Error', await motor.autorizar('1990'));
    final sinFacturar = await motor.anular(otra, 'Error', await motor.autorizar('1990'));

    expect(anulada.pendienteFel, 'anularFel');
    expect(sinFacturar.pendienteFel, isNull);
  });

  test('sin motivo no se anula', () async {
    final venta = await vender();

    await expectLater(motor.anular(venta, '  ', await motor.autorizar('1990')), throwsA(isA<FaltaMotivoDeAnulacion>()));
  });

  test('sin conexión no se anula', () async {
    final venta = await vender();
    api.conectada = false;

    await expectLater(motor.anular(venta, 'x', await motor.autorizar('1990')), throwsA(isA<SinConexion>()));
  });

  test('primero sube la Venta si seguía en la cola', () async {
    api.conectada = false;
    final venta = await vender();
    api.conectada = true;

    await motor.anular(venta, 'x', await motor.autorizar('1990'));

    expect(api.anulaciones, hasLength(1));
  });

  test('con el Turno de la Venta ya cortado no se anula', () async {
    final venta = await vender();
    api.turnosCortados.add(venta.aJson()['turnoId'] as String);

    await expectLater(
      motor.anular(venta, 'x', await motor.autorizar('1990')),
      throwsA(isA<ErrorApi>().having((e) => e.codigo, 'código', 'turno_cerrado')),
    );
  });
}
