import 'package:flutter_test/flutter_test.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/formato.dart';

void main() {
  group('Formato de Guatemala', () {
    test('los montos se muestran como Q1,234.50', () {
      expect(formatoQuetzales(const Dinero(123450)), 'Q1,234.50');
      expect(formatoQuetzales(const Dinero(0)), 'Q0.00');
      expect(formatoQuetzales(const Dinero(5)), 'Q0.05');
      expect(formatoQuetzales(const Dinero(-1250)), '-Q12.50');
      expect(formatoQuetzales(const Dinero(123456789)), 'Q1,234,567.89');
    });

    test('las fechas se muestran día/mes/año en hora de Guatemala', () {
      // 16/12/2026 03:00 UTC son las 9:00 p. m. del 15/12 en Guatemala (-06:00).
      expect(formatoFecha(DateTime.utc(2026, 12, 16, 3)), '15/12/2026');
      expect(formatoFecha(DateTime.utc(2026, 1, 5, 18)), '05/01/2026');
    });

    test('la hora se muestra como 6:40 AM en hora de Guatemala', () {
      expect(formatoHora(DateTime.utc(2026, 12, 15, 12, 40)), '6:40 AM');
      expect(formatoHora(DateTime.utc(2026, 12, 15, 21, 15)), '3:15 PM');
    });
  });
}
