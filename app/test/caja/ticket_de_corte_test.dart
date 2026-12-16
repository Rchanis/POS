import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/pin.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/documentos/ticket.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/l10n/textos_es.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 36: el corte guarda lo que va en su Ticket, con el desglose por Cajero.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;
  var ahora = DateTime.utc(2026, 12, 16, 14);

  setUp(() async {
    ahora = DateTime.utc(2026, 12, 16, 14);
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('cemento', 'Cemento', 100))
      ..usuarios = [
        {'id': 'u-dueno', 'nombre': 'Don Beto', 'rol': 'Dueno', 'hashPin': Pin.hash('1990')},
        {'id': 'u-luis', 'nombre': 'Luis', 'rol': 'Cajero', 'hashPin': Pin.hash('4821')},
      ];
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba, ahora: () => ahora);
    await motor.sincronizar();
    await motor.abrirTurno(const Dinero(10000));
  });

  Future<Venta> vender() async {
    await motor.agregarForma((await motor.productos()).single.formasDeVenta.single, Cantidad.entera(1));
    return motor.cobrar([Pago.efectivo(const Dinero(10000))]);
  }

  test('el corte lleva apertura, Entradas y Salidas, rango de Tickets y el desglose por Cajero', () async {
    await vender();
    await motor.registrarMovimientoEfectivo(TipoMovimiento.entrada, const Dinero(2000), 'Cambio');
    await motor.registrarMovimientoEfectivo(TipoMovimiento.salida, const Dinero(500), 'Agua');
    motor.cambiarUsuario();
    api.conectada = true;
    await motor.entrar('u-luis', '4821');
    await vender();
    await vender();

    final corte = await motor.cortar(contado: const Dinero(41500), seQueda: const Dinero(10000));

    expect(corte.abiertoEn, ahora);
    expect(corte.entradas, const Dinero(2000));
    expect(corte.salidas, const Dinero(500));
    expect(corte.rangoDeTickets, ('C1-0001', 'C1-0003'));
    expect({for (final c in corte.porCajero) c.nombre: (c.ventas, c.total)}, {
      'Don Beto': (1, const Dinero(10000)),
      'Luis': (2, const Dinero(20000)),
    });
    final texto = Ticket.deCorte(corte, (await motor.configuracion())!, TextosEs()).comoTexto(columnas: 40);
    expect(texto, contains('CORTE DE CAJA'));
    expect(texto, contains('C1-0001 a C1-0003'));
    expect(texto, contains('Luis'));
    expect(texto, contains('Q415.00'));
    expect(texto, isNot(contains('Costo')));
  });

  test('las Ventas anuladas salen aparte en el corte', () async {
    final venta = await vender();
    await motor.anular(venta, 'Error', await motor.autorizar('1990'));

    final corte = await motor.cortar(contado: const Dinero(10000), seQueda: Dinero.cero);

    expect(corte.anuladas, (1, const Dinero(10000)));
  });

  test('avisa si el Turno está abierto desde ayer, sin dejar de vender', () async {
    expect(await motor.turnoDesdeAyer(), isFalse);
    ahora = DateTime.utc(2026, 12, 17, 15);

    expect(await motor.turnoDesdeAyer(), isTrue);
    await vender();
  });
}
