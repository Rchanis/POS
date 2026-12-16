import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 04: la Caja baja el catálogo y lo sigue mostrando sin conexión.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() {
    api = ApiFalsa();
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
  });

  test('con internet la Caja baja el catálogo y la configuración', () async {
    api.guardarProducto(productoPorPieza('p1', 'Refresco 600 ml', 7.5));
    api.guardarProducto(productoPorPieza('p2', 'Pan dulce', 1.5));

    await motor.sincronizar();

    expect((await motor.productos()).map((p) => p.nombre), ['Refresco 600 ml', 'Pan dulce']);
    expect((await motor.configuracion())!.nombreNegocio, 'Ferretería El Clavo');
    expect((await motor.configuracion())!.nombreCaja, 'Caja 1');
  });

  test('la siguiente bajada trae solo los cambios y los aplica', () async {
    api.guardarProducto(productoPorPieza('p1', 'Refresco', 7.5));
    api.guardarProducto(productoPorPieza('p2', 'Pan dulce', 1.5));
    await motor.sincronizar();

    api.guardarProducto(productoPorPieza('p1', 'Refresco 600 ml', 8));
    await motor.sincronizar();

    final productos = await motor.productos();
    expect(productos.map((p) => p.nombre), ['Refresco 600 ml', 'Pan dulce']);
    expect(productos.first.precio!.centavos, 800);
  });

  test('sin conexión sigue mostrando y buscando Productos por nombre', () async {
    api.guardarProducto(productoPorPieza('p1', 'Refresco 600 ml', 7.5));
    api.guardarProducto(productoPorPieza('p2', 'Pan dulce', 1.5));
    api.guardarProducto(productoPorPieza('p3', 'Jabón en barra', 6));
    await motor.sincronizar();

    api.conectada = false;
    final resultado = await motor.sincronizar();

    expect(resultado.conectado, isFalse);
    expect(await motor.productos(), hasLength(3));
    expect((await motor.buscar('pan')).map((p) => p.nombre), ['Pan dulce']);
    expect((await motor.buscar('JABON')).map((p) => p.nombre), ['Jabón en barra']);
    expect((await motor.buscar('600')).map((p) => p.nombre), ['Refresco 600 ml']);
    expect(await motor.buscar('tornillo'), isEmpty);
  });

  test('las Existencias bajan con el Producto, para la Lista con buscador (ticket 18)', () async {
    api.guardarProducto({
      ...productoPorPieza('clavo', 'Clavo 2"', 28),
      'unidadBase': {'codigo': 'lb', 'nombre': 'libra', 'plural': 'libras', 'decimales': 3},
      'unidadAlmacen': {'nombre': 'caja', 'plural': 'cajas', 'equivalencia': 50},
      'existencias': 162,
    });
    api.guardarProducto({...productoPorPieza('corte', 'Corte de llave', 15), 'llevaExistencias': false});

    await motor.sincronizar();

    final productos = await motor.productos();
    expect(productos.first.existenciasComoTexto, '3 cajas y 12 lb');
    expect(productos.last.llevaExistencias, isFalse);
  });
}
