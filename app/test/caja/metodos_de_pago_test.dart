import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';
import 'apoyo/fotos_en_memoria.dart';

/// Ticket 11: varios métodos de pago y Comprobante de pago.
void main() {
  late ApiFalsa api;
  late FotosEnMemoria fotos;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('refresco', 'Refresco', 7.5))
      ..metodosPago = [
        {'nombre': 'Efectivo', 'encendido': true, 'pideComprobante': false},
        {'nombre': 'Tarjeta', 'encendido': true, 'pideComprobante': false},
        {'nombre': 'Transferencia', 'encendido': true, 'pideComprobante': true},
        {'nombre': 'Cheque', 'encendido': false, 'pideComprobante': false},
      ];
    fotos = FotosEnMemoria();
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba, fotos: fotos);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<void> agregarRefrescos(int n) async {
    for (var i = 0; i < n; i++) {
      await motor.agregar((await motor.productos()).single);
    }
  }

  test('la Caja conoce los métodos encendidos y cuáles piden Comprobante', () async {
    final metodos = await motor.metodosDePago();

    expect(metodos.map((m) => m.nombre), ['Efectivo', 'Tarjeta', 'Transferencia']);
    expect(metodos.where((m) => m.pideComprobante).map((m) => m.nombre), ['Transferencia']);
  });

  test('una Venta se paga con varios métodos y el vuelto sale solo del efectivo', () async {
    await agregarRefrescos(4); // Q30

    final venta = await motor.cobrar([
      const Pago(metodo: 'Tarjeta', monto: Dinero(2000)),
      Pago.efectivo(const Dinero(2000)),
    ]);

    expect(venta.vuelto, const Dinero(1000));
    expect(venta.pagos.map((p) => (p.metodo, p.monto)), [('Tarjeta', const Dinero(2000)), ('Efectivo', const Dinero(1000))]);
  });

  test('lo que no es efectivo no puede pasar del total ni dar vuelto', () async {
    await agregarRefrescos(2); // Q15

    expect(() => motor.cobrar([const Pago(metodo: 'Tarjeta', monto: Dinero(2000))]), throwsA(isA<PagoInvalido>()));
  });

  test('un método apagado o desconocido no se acepta', () async {
    await agregarRefrescos(1);

    expect(() => motor.cobrar([const Pago(metodo: 'Cheque', monto: Dinero(750))]), throwsA(isA<PagoInvalido>()));
  });

  test('el método que pide Comprobante no cobra sin foto ni referencia', () async {
    await agregarRefrescos(1);

    expect(() => motor.cobrar([const Pago(metodo: 'Transferencia', monto: Dinero(750))]), throwsA(isA<FaltaComprobante>()));
  });

  test('el Comprobante se captura sin conexión y sube con la Venta', () async {
    api.conectada = false;
    await agregarRefrescos(1);
    final ruta = await fotos.guardar(Uint8List.fromList([1, 2, 3]));

    final venta = await motor.cobrar([
      Pago(metodo: 'Transferencia', monto: const Dinero(750), comprobante: ComprobantePago(referencia: '998877', foto: ruta)),
    ]);
    api.conectada = true;
    await motor.sincronizar();

    final subida = api.recibidas[venta.id]!['datos'] as Map<String, Object?>;
    final pago = (subida['pagos'] as List<Object?>).single as Map<String, Object?>;
    expect(pago['comprobante'], {'referencia': '998877', 'foto': 'AQID'});
    expect(subida['marcas'], isEmpty);
  });

  test('si la foto se pierde antes de subir, la Venta sube marcada "comprobante pendiente"', () async {
    api.conectada = false;
    await agregarRefrescos(1);
    final ruta = await fotos.guardar(Uint8List.fromList([1, 2, 3]));
    final venta = await motor.cobrar([
      Pago(metodo: 'Transferencia', monto: const Dinero(750), comprobante: ComprobantePago(foto: ruta)),
    ]);

    fotos.perder(ruta);
    api.conectada = true;
    await motor.sincronizar();

    final subida = api.recibidas[venta.id]!['datos'] as Map<String, Object?>;
    expect(subida['marcas'], ['comprobante pendiente']);
  });

  test('el corte muestra los totales por método con su número de operaciones y las Ventas con comprobante pendiente',
      () async {
    await agregarRefrescos(2); // Q15 efectivo
    await motor.cobrar([Pago.efectivo(const Dinero(2000))]);
    await agregarRefrescos(2); // Q15 tarjeta
    await motor.cobrar([const Pago(metodo: 'Tarjeta', monto: Dinero(1500))]);
    await agregarRefrescos(4); // Q30: Q10 tarjeta + Q20 efectivo
    await motor.cobrar([const Pago(metodo: 'Tarjeta', monto: Dinero(1000)), Pago.efectivo(const Dinero(2000))]);
    final ruta = await fotos.guardar(Uint8List.fromList([9]));
    await agregarRefrescos(1);
    final transferencia = await motor.cobrar([
      Pago(metodo: 'Transferencia', monto: const Dinero(750), comprobante: ComprobantePago(foto: ruta)),
    ]);
    fotos.perder(ruta);

    final corte = await motor.cortar(contado: const Dinero(3500), seQueda: Dinero.cero);

    expect(corte.porMetodo.map((m) => (m.metodo, m.total, m.operaciones)), [
      ('Efectivo', const Dinero(3500), 2),
      ('Tarjeta', const Dinero(2500), 2),
      ('Transferencia', const Dinero(750), 1),
    ]);
    expect(corte.ventasConComprobantePendiente, [transferencia.numero]);
    expect(corte.resultado, ResultadoCorte.cuadra);
  });
}
