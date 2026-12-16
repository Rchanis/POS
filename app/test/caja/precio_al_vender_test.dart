import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/catalogo/producto.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 15: Precio al vender.
void main() {
  late MotorCaja motor;

  setUp(() async {
    final api = ApiFalsa()
      ..guardarProducto({
        'id': 'flete',
        'nombre': 'Flete',
        'unidadBase': {'codigo': 'pza', 'nombre': 'pieza', 'plural': 'piezas', 'decimales': 0},
        'precio': null,
        'precioAlVender': true,
        'precioSugerido': 50,
      })
      ..guardarProducto({
        'id': 'corte',
        'nombre': 'Corte especial',
        'unidadBase': {'codigo': 'pza', 'nombre': 'pieza', 'plural': 'piezas', 'decimales': 0},
        'precio': null,
        'precioAlVender': true,
        'precioSugerido': null,
      });
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
  });

  Future<Producto> producto(String id) async => (await motor.productos()).firstWhere((p) => p.id == id);

  test('el Producto pide el total al agregarlo, partiendo del sugerido si hay', () async {
    final flete = await producto('flete');
    final corte = await producto('corte');

    expect(flete.precioAlVender, isTrue);
    expect(flete.seAgregaConUnToque, isFalse);
    expect(flete.precioSugerido, const Dinero(5000));
    expect(corte.precioSugerido, isNull);
  });

  test('la nota opcional se guarda en la línea y sale en la Venta sin Autorización del Dueño', () async {
    await motor.agregarConPrecio(await producto('flete'), const Dinero(7500), nota: 'flete a zona 7');

    final venta = await motor.cobrar([Pago.efectivo(const Dinero(7500))]);

    final linea = (venta.aJson()['lineas'] as List<Object?>).single as Map<String, Object?>;
    expect(linea['nota'], 'flete a zona 7');
    expect(linea['total'], 75.0);
    expect(linea['precioLista'], 50.0);
    expect(linea['precioCobrado'], 75.0);
    expect(linea['autorizadoPor'], isNull);
    expect(venta.total, const Dinero(7500));
  });

  test('sin sugerido el precio de lista queda en el cobrado', () async {
    await motor.agregarConPrecio(await producto('corte'), const Dinero(12000));

    final venta = await motor.cobrar([Pago.efectivo(const Dinero(12000))]);

    final linea = (venta.aJson()['lineas'] as List<Object?>).single as Map<String, Object?>;
    expect((linea['precioLista'], linea['nota']), (120.0, null));
  });

  test('no acepta Q0', () async {
    expect(() async => motor.agregarConPrecio(await producto('flete'), Dinero.cero), throwsA(isA<MontoInvalido>()));
  });

  test('un Producto con Precio al vender no se agrega como si tuviera precio fijo', () async {
    expect(() async => motor.agregar(await producto('flete')), throwsA(isA<NecesitaPrecio>()));
  });
}
