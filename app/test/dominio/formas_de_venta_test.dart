import 'package:flutter_test/flutter_test.dart';
import 'package:pos/catalogo/producto.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';

/// Ticket 12: lo que ve el Cajero de un Producto con Presentaciones.
void main() {
  final metro = Unidades.porCodigo('m')!;
  final pieza = Unidades.porCodigo('pza')!;

  Producto tubo({Dinero precioPieza = const Dinero(7200)}) => Producto(
        id: 'tubo',
        nombre: 'Tubo PVC',
        unidadBase: metro,
        precio: const Dinero(1200),
        presentaciones: [
          Presentacion(id: 'pieza', nombre: 'Pieza de 6 m', unidad: pieza, equivalencia: 6, precio: precioPieza),
        ],
      );

  test('las formas de venta son la Unidad base y luego las Presentaciones', () {
    expect(tubo().formasDeVenta.map((f) => (f.nombrePropio, f.unidad.nombre, f.precio)), [
      (null, 'metro', const Dinero(1200)),
      ('Pieza de 6 m', 'pieza', const Dinero(7200)),
    ]);
  });

  test('al precio normal la Presentación no muestra aviso', () {
    expect(tubo().formasDeVenta.last.precioNormal, isNull);
  });

  test('con otro precio muestra el aviso suave: al precio normal serían Q72', () {
    expect(tubo(precioPieza: const Dinero(7000)).formasDeVenta.last.precioNormal, const Dinero(7200));
  });

  test('solo se agrega con un toque un Producto por pieza sin Presentaciones', () {
    final refresco = Producto(id: 'r', nombre: 'Refresco', unidadBase: pieza, precio: const Dinero(750));
    expect(refresco.seAgregaConUnToque, isTrue);
    expect(tubo().seAgregaConUnToque, isFalse);
    expect(Producto(id: 'c', nombre: 'Clavo', unidadBase: Unidades.porCodigo('lb')!, precio: const Dinero(800)).seAgregaConUnToque,
        isFalse);
  });

  test('una Unidad de medida propia viaja con sus decimales', () {
    final json = {
      'id': 'lasana',
      'nombre': 'Lasaña',
      'unidadBase': {'codigo': 'prc', 'nombre': 'porción', 'plural': 'porciones', 'decimales': 0},
      'precio': 35,
    };
    final lasana = Producto.deJson(json);
    expect(lasana.unidadBase.nombre, 'porción');
    expect(lasana.unidadBase.acepta(const Cantidad(1500)), isFalse);
    expect(lasana.formasDeVenta.single.unidad.nombre, 'porción');
  });
}
