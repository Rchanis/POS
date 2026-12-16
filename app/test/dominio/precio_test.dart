import 'package:flutter_test/flutter_test.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/dominio/precio.dart';

void main() {
  group('Total de línea', () {
    test('usa la Cantidad exacta y redondea al centavo al final', () {
      // 0.714 lb de clavo a Q28 = Q19.992 → Q19.99
      expect(Precio.totalLinea(const Cantidad(714), const Dinero(2800)), const Dinero(1999));
      // 2.5 m de tubo a Q12 = Q30
      expect(Precio.totalLinea(const Cantidad(2500), const Dinero(1200)), const Dinero(3000));
      // 3 refrescos a Q7.50
      expect(Precio.totalLinea(Cantidad.entera(3), const Dinero(750)), const Dinero(2250));
    });

    test('redondea a la mitad hacia arriba', () {
      // 0.125 lb a Q1 = Q0.125 → Q0.13
      expect(Precio.totalLinea(const Cantidad(125), const Dinero(100)), const Dinero(13));
    });
  });

  group('Precio sugerido de Presentación', () {
    test('es precio base × Equivalencia', () {
      // Pieza de 6 m de tubo a Q12/m = Q72
      expect(Precio.sugeridoPresentacion(const Dinero(1200), 6), const Dinero(7200));
      // Caja de 50 lb de clavo a Q28/lb = Q1,400
      expect(Precio.sugeridoPresentacion(const Dinero(2800), 50), const Dinero(140000));
      // Fardo de 12 refrescos a Q7.50 = Q90
      expect(Precio.sugeridoPresentacion(const Dinero(750), 12), const Dinero(9000));
    });
  });

  group('IVA', () {
    test('Régimen General: gravable = total / 1.12 e IVA = total − gravable', () {
      final d = Precio.desglose(const Dinero(11200), Regimen.general)!;
      expect(d.gravable, const Dinero(10000));
      expect(d.iva, const Dinero(1200));
    });

    test('Régimen General redondea el gravable y el IVA cuadra con el total', () {
      // Q72 / 1.12 = 64.2857 → Q64.29; IVA = Q7.71
      final d = Precio.desglose(const Dinero(7200), Regimen.general)!;
      expect(d.gravable, const Dinero(6429));
      expect(d.iva, const Dinero(771));
    });

    test('Pequeño Contribuyente no desglosa', () {
      expect(Precio.desglose(const Dinero(7200), Regimen.pequenoContribuyente), isNull);
    });
  });

  group('Aviso de Consumidor Final', () {
    test('aparece desde el tope de Q2,500', () {
      expect(Precio.necesitaNitOCui(const Dinero(249999)), isFalse);
      expect(Precio.necesitaNitOCui(const Dinero(250000)), isTrue);
    });

    test('el tope es un parámetro', () {
      expect(Precio.necesitaNitOCui(const Dinero(150000), tope: const Dinero(100000)), isTrue);
    });
  });
}
