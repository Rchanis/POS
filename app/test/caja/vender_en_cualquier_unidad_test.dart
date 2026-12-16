import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/catalogo/producto.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 13: vender en cualquier unidad, por Cantidad o por Monto.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto({
        'id': 'tubo',
        'nombre': 'Tubo PVC',
        'unidadBase': {'codigo': 'm', 'nombre': 'metro', 'plural': 'metros', 'decimales': 2},
        'precio': 12,
        'presentaciones': [
          {
            'id': 'pieza6',
            'nombre': 'Pieza de 6 m',
            'unidad': {'codigo': 'pza', 'nombre': 'pieza', 'plural': 'piezas', 'decimales': 0},
            'equivalencia': 6,
            'precio': 70,
          },
        ],
      })
      ..guardarProducto({
        'id': 'clavo',
        'nombre': 'Clavo 2"',
        'unidadBase': {'codigo': 'lb', 'nombre': 'libra', 'plural': 'libras', 'decimales': 3},
        'precio': 28,
      });
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<Producto> producto(String id) async => (await motor.productos()).firstWhere((p) => p.id == id);

  test('vender una Presentación guarda la Cantidad en su unidad y su precio', () async {
    final pieza = (await producto('tubo')).formasDeVenta.last;

    await motor.agregarForma(pieza, Cantidad.entera(2));
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(14000))]);

    final linea = (venta.aJson()['lineas'] as List<Object?>).single as Map<String, Object?>;
    expect(linea['presentacionId'], 'pieza6');
    expect(linea['descripcion'], 'Tubo PVC (Pieza de 6 m)');
    expect(linea['cantidad'], 2.0);
    expect(linea['unidad'], 'pza');
    expect(linea['precioLista'], 70.0);
    expect(linea['total'], 140.0);
  });

  test('en una unidad con decimales se vende la Cantidad exacta', () async {
    final porMetro = (await producto('tubo')).formasDeVenta.first;

    await motor.agregarForma(porMetro, const Cantidad(2500));

    expect(motor.ventaEnCurso.lineas.single.total, const Dinero(3000));
  });

  test('solo acepta los decimales permitidos por la unidad', () async {
    final tubo = await producto('tubo');

    expect(() => motor.agregarForma(tubo.formasDeVenta.last, const Cantidad(1500)), throwsA(isA<CantidadNoPermitida>()));
    expect(() => motor.agregarForma(tubo.formasDeVenta.first, const Cantidad(2555)), throwsA(isA<CantidadNoPermitida>()));
    expect(motor.ventaEnCurso.lineas, isEmpty);
  });

  test('"Q20 de clavo" calcula 0.714 lb y cobra Q20', () async {
    final porLibra = (await producto('clavo')).formasDeVenta.single;

    await motor.agregarPorMonto(porLibra, const Dinero(2000));

    final linea = motor.ventaEnCurso.lineas.single;
    expect(linea.cantidad, const Cantidad(714));
    expect(linea.total, const Dinero(2000));
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(2000))]);
    final guardada = (venta.aJson()['lineas'] as List<Object?>).single as Map<String, Object?>;
    expect((guardada['cantidad'], guardada['total'], guardada['precioLista']), (0.714, 20.0, 28.0));
    expect(venta.total, const Dinero(2000));
  });

  test('cambiar la Cantidad de una línea por monto vuelve a calcular con el precio', () async {
    final porLibra = (await producto('clavo')).formasDeVenta.single;
    await motor.agregarPorMonto(porLibra, const Dinero(2000));

    motor.cambiarCantidad(0, Cantidad.entera(1));

    expect(motor.ventaEnCurso.lineas.single.total, const Dinero(2800));
  });

  test('la misma forma vuelve a sumar en su línea; otra forma va en otra línea', () async {
    final tubo = await producto('tubo');

    await motor.agregarForma(tubo.formasDeVenta.last, Cantidad.entera(1));
    await motor.agregarForma(tubo.formasDeVenta.last, Cantidad.entera(1));
    await motor.agregarForma(tubo.formasDeVenta.first, Cantidad.entera(3));

    expect(motor.ventaEnCurso.lineas.map((l) => (l.descripcion, l.cantidad)), [
      ('Tubo PVC (Pieza de 6 m)', Cantidad.entera(2)),
      ('Tubo PVC', Cantidad.entera(3)),
    ]);
  });
}
