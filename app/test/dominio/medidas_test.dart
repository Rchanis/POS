import 'package:flutter_test/flutter_test.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';

void main() {
  final pieza = Unidades.porCodigo('pza')!;
  final metro = Unidades.porCodigo('m')!;
  final libra = Unidades.porCodigo('lb')!;
  final kilo = Unidades.porCodigo('kg')!;

  group('Unidades predefinidas', () {
    test('están las doce del spec', () {
      expect(Unidades.predefinidas.map((u) => u.nombre), [
        'pieza', 'metro', 'centímetro', 'pie', 'pulgada', 'kilo', 'libra', 'onza', 'gramo', 'quintal', 'litro', 'galón',
      ]);
    });

    test('tienen sus conversiones estándar', () {
      expect(Medidas.equivalenciaEstandar(Unidades.porCodigo('qq')!, libra), 100);
      expect(Medidas.equivalenciaEstandar(libra, Unidades.porCodigo('oz')!), closeTo(16, 1e-9));
      expect(Medidas.equivalenciaEstandar(kilo, libra), closeTo(2.20462, 1e-5));
      expect(Medidas.equivalenciaEstandar(metro, Unidades.porCodigo('cm')!), closeTo(100, 1e-9));
      expect(Medidas.equivalenciaEstandar(Unidades.porCodigo('pie')!, Unidades.porCodigo('plg')!), closeTo(12, 1e-9));
      expect(Medidas.equivalenciaEstandar(Unidades.porCodigo('gal')!, Unidades.porCodigo('l')!), closeTo(3.78541, 1e-5));
    });

    test('no convierten entre dimensiones distintas ni con unidades propias', () {
      final porcion = Unidad.propia(codigo: 'porc', nombre: 'porción', plural: 'porciones', decimales: 0);
      expect(Medidas.equivalenciaEstandar(metro, libra), isNull);
      expect(Medidas.equivalenciaEstandar(pieza, metro), isNull);
      expect(Medidas.equivalenciaEstandar(porcion, pieza), isNull);
    });
  });

  group('Decimales por unidad', () {
    test('la pieza no acepta decimales y el metro sí', () {
      expect(Medidas.leerCantidad('1.5', pieza), isNull);
      expect(Medidas.leerCantidad('2', pieza), Cantidad.entera(2));
      expect(Medidas.leerCantidad('2.5', metro), const Cantidad(2500));
    });

    test('una Cantidad con más decimales de los permitidos se rechaza', () {
      expect(Medidas.leerCantidad('0.714', libra), const Cantidad(714));
      expect(Medidas.leerCantidad('0.7145', libra), isNull);
      expect(Medidas.leerCantidad('2.555', metro), isNull);
      expect(metro.acepta(const Cantidad(2555)), isFalse);
      expect(metro.acepta(const Cantidad(2550)), isTrue);
    });

    test('ninguna unidad acepta más de 3 decimales', () {
      expect(() => Unidad.propia(codigo: 'x', nombre: 'x', plural: 'x', decimales: 4), throwsArgumentError);
    });

    test('no acepta texto que no es número ni Cantidades negativas', () {
      expect(Medidas.leerCantidad('abc', metro), isNull);
      expect(Medidas.leerCantidad('-1', metro), isNull);
      expect(Medidas.leerCantidad('', metro), isNull);
    });
  });

  group('Conversión con Equivalencia', () {
    test('tubo: 2 piezas de 6 m son 12 m en Unidad base', () {
      expect(Medidas.aBase(Cantidad.entera(2), 6, metro), Cantidad.entera(12));
    });

    test('clavo: 1 caja de 50 lb son 50 lb, y 125 lb son 2.5 cajas', () {
      expect(Medidas.aBase(Cantidad.entera(1), 50, libra), Cantidad.entera(50));
      expect(Medidas.deBase(Cantidad.entera(125), 50), 2.5);
    });

    test('carne: una caja de 20 kg vendida por libra son 44.092 lb', () {
      final equivalencia = 20 * Medidas.equivalenciaEstandar(kilo, libra)!;
      expect(Medidas.aBase(Cantidad.entera(1), equivalencia, libra), const Cantidad(44092));
    });

    test('refresco: 2 fardos de 12 son 24 piezas', () {
      expect(Medidas.aBase(Cantidad.entera(2), 12, pieza), Cantidad.entera(24));
    });

    test('redondea a los decimales de la Unidad base', () {
      // 1 pieza de 1.5 lb → 1.5 lb; 1 bandeja de 2.3333 m → 2.33 m.
      expect(Medidas.aBase(Cantidad.entera(1), 2.3333, metro), const Cantidad(2330));
    });
  });

  group('Formato con Unidad de almacén', () {
    const caja = UnidadDeAlmacen(nombre: 'caja', plural: 'cajas', equivalencia: 50);

    test('162 lb con caja de 50 lb es "3 cajas y 12 lb"', () {
      expect(Medidas.formatoAlmacen(Cantidad.entera(162), libra, caja), '3 cajas y 12 lb');
    });

    test('casos de borde', () {
      expect(Medidas.formatoAlmacen(Cantidad.entera(150), libra, caja), '3 cajas');
      expect(Medidas.formatoAlmacen(Cantidad.entera(50), libra, caja), '1 caja');
      expect(Medidas.formatoAlmacen(const Cantidad(12500), libra, caja), '12.5 lb');
      expect(Medidas.formatoAlmacen(const Cantidad(62500), libra, caja), '1 caja y 12.5 lb');
      expect(Medidas.formatoAlmacen(Cantidad.entera(-12), libra, caja), '-12 lb');
    });
  });

  group('Venta por monto', () {
    test('Q20 de clavo a Q28/lb da 0.714 lb', () {
      expect(Medidas.cantidadPorMonto(const Dinero(2000), const Dinero(2800), libra), const Cantidad(714));
    });

    test('redondea a los decimales de la unidad', () {
      // Q10 de cable a Q3/m = 3.333… → 3.33 m
      expect(Medidas.cantidadPorMonto(const Dinero(1000), const Dinero(300), metro), const Cantidad(3330));
      // Q50 a Q12/m = 4.1666… → 4.17 m
      expect(Medidas.cantidadPorMonto(const Dinero(5000), const Dinero(1200), metro), const Cantidad(4170));
    });
  });

  group('Formato de Cantidad', () {
    test('muestra solo los decimales que hacen falta', () {
      expect(Medidas.formato(const Cantidad(2500), metro), '2.5 m');
      expect(Medidas.formato(const Cantidad(714), libra), '0.714 lb');
      expect(Medidas.formato(Cantidad.entera(3), pieza), '3 pza');
    });
  });

  test('ticket 34: lo contado en Unidad de almacén + base se suma en Unidad base', () {
    const caja = UnidadDeAlmacen(nombre: 'caja', plural: 'cajas', equivalencia: 24);

    expect(Medidas.contadoEnBase(enAlmacen: 3, enBase: 5, almacen: caja), Cantidad.entera(77));
    expect(Medidas.contadoEnBase(enBase: 2.5), const Cantidad(2500));
    expect(Medidas.contadoEnBase(enAlmacen: 1, almacen: caja), Cantidad.entera(24));
  });
}
