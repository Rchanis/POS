import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 17: escanear agrega 1 de la forma de ese código, también sin conexión.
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
        'codigo': '7401000000011',
        'presentaciones': [
          {
            'id': 'pieza6',
            'nombre': 'Pieza de 6 m',
            'unidad': {'codigo': 'pza', 'nombre': 'pieza', 'plural': 'piezas', 'decimales': 0},
            'equivalencia': 6,
            'precio': 70,
            'codigo': '7401000000028',
          },
        ],
      })
      ..guardarProducto({...productoPorPieza('refresco', 'Refresco 600 ml', 7.5), 'codigo': '7501055300075'})
      ..guardarProducto({
        ...productoPorPieza('corte', 'Corte de llave', 0),
        'precio': null,
        'precioAlVender': true,
        'codigo': '2000000000015',
      });
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  test('escanear el código de una Presentación agrega 1 de esa Presentación', () async {
    await motor.escanear('7401000000028');

    final linea = motor.ventaEnCurso.lineas.single;
    expect(linea.descripcion, 'Tubo PVC (Pieza de 6 m)');
    expect(linea.total.centavos, 7000);
  });

  test('escanear dos veces el mismo código suma en la misma línea', () async {
    await motor.escanear('7501055300075');
    await motor.escanear('7501055300075');

    expect(motor.ventaEnCurso.lineas.single.total.centavos, 1500);
  });

  test('el código de la Unidad base agrega 1 metro', () async {
    await motor.escanear('7401000000011');

    expect(motor.ventaEnCurso.lineas.single.total.centavos, 1200);
  });

  test('un código no registrado avisa y no agrega nada', () async {
    await expectLater(motor.escanear('0000000000000'), throwsA(isA<CodigoNoRegistrado>()));
    expect(motor.ventaEnCurso.lineas, isEmpty);
  });

  test('un Producto con precio al vender pide el precio', () async {
    await expectLater(
      motor.escanear('2000000000015'),
      throwsA(isA<PrecioAlVenderEscaneado>().having((e) => e.producto.nombre, 'producto', 'Corte de llave')),
    );
  });

  test('funciona sin conexión', () async {
    api.conectada = false;

    await motor.escanear('7501055300075');

    expect(motor.ventaEnCurso.lineas, hasLength(1));
  });

  test('el buscador encuentra por nombre y por código', () async {
    expect((await motor.buscar('7401000000028')).map((p) => p.nombre), ['Tubo PVC']);
    expect((await motor.buscar('7501055')).map((p) => p.nombre), ['Refresco 600 ml']);
    expect((await motor.buscar('tubo')).map((p) => p.nombre), ['Tubo PVC']);
  });
}
