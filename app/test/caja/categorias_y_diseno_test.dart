import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/diseno_caja.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 16: la Caja baja las Categorías y su Diseño, y muestra los botones en el orden del Dueño.
void main() {
  late ApiFalsa api;
  late MotorCaja motor;

  setUp(() {
    api = ApiFalsa();
    motor = MotorCaja(api: api, base: BaseLocalEnMemoria(), dispositivo: api.dispositivo, usuario: duenoDePrueba);
  });

  test('sin Diseño guardado usa Botones medianos', () async {
    await motor.sincronizar();

    final diseno = await motor.diseno();
    expect(diseno.tipo, TipoDiseno.botones);
    expect(diseno.tamano, TamanoBoton.mediano);
    expect(diseno.mostrarExistencias, isFalse);
  });

  test('baja el Diseño de su Caja y las Categorías del Negocio', () async {
    api.diseno = {'tipo': 'Lista', 'tamano': 'Grande', 'mostrarExistencias': true, 'orden': <Object?>[]};
    api.categorias = [
      {'id': 'c1', 'nombre': 'Tornillería'},
      {'id': 'c2', 'nombre': 'Pinturas'},
    ];

    await motor.sincronizar();

    final diseno = await motor.diseno();
    expect(diseno.tipo, TipoDiseno.lista);
    expect(diseno.tamano, TamanoBoton.grande);
    expect(diseno.mostrarExistencias, isTrue);
    expect((await motor.categorias()).map((c) => c.nombre), ['Tornillería', 'Pinturas']);
  });

  test('los botones siguen el orden que arrastró el Dueño; los nuevos van al final', () async {
    api.guardarProducto(productoPorPieza('p1', 'Clavo', 1));
    api.guardarProducto(productoPorPieza('p2', 'Martillo', 85));
    api.guardarProducto(productoPorPieza('p3', 'Lija', 4));
    api.guardarProducto(productoPorPieza('p4', 'Thinner', 30));
    api.diseno = {'tipo': 'Botones', 'tamano': 'Mediano', 'mostrarExistencias': false, 'orden': ['p3', 'p1']};

    await motor.sincronizar();

    final diseno = await motor.diseno();
    final ordenados = diseno.ordenar(await motor.productos());
    expect(ordenados.map((p) => p.nombre), ['Lija', 'Clavo', 'Martillo', 'Thinner']);
  });

  test('filtra los botones por Categoría', () async {
    api.guardarProducto({...productoPorPieza('p1', 'Clavo', 1), 'categoriaId': 'c1'});
    api.guardarProducto({...productoPorPieza('p2', 'Látex blanco', 120), 'categoriaId': 'c2'});
    api.guardarProducto(productoPorPieza('p3', 'Lija', 4));
    await motor.sincronizar();

    final productos = await motor.productos();
    expect(DisenoCaja.deCategoria(productos, 'c2').map((p) => p.nombre), ['Látex blanco']);
    expect(DisenoCaja.deCategoria(productos, null).length, 3);
  });

  test('el color y la foto del botón llegan con el Producto', () async {
    api.guardarProducto({...productoPorPieza('p1', 'Clavo', 1), 'color': '#E53935', 'foto': 'aGVsbG8='});
    await motor.sincronizar();

    final clavo = (await motor.productos()).single;
    expect(clavo.color, '#E53935');
    expect(clavo.foto, 'aGVsbG8=');
  });
}
