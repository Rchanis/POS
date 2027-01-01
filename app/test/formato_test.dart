import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/formato.dart';

void main() {
  test('montos como en Guatemala', () {
    String q(String monto) => quetzales(Decimal.parse(monto));
    expect(q('1234.5'), 'Q1,234.50');
    expect(q('0'), 'Q0.00');
    expect(q('999.999'), 'Q1,000.00');
    expect(q('1234567.891'), 'Q1,234,567.89');
    expect(q('-1770'), '−Q1,770.00');
    expect(q('-0.001'), 'Q0.00');
  });

  test('fechas día/mes/año', () {
    expect(fecha(DateTime(2027, 1, 9)), '09/01/2027');
  });

  test('lee los números como los escribe una persona', () {
    String? n(String texto) => leerNumero(texto)?.toString();
    expect(n('1250.5'), '1250.5');
    expect(n(' Q1,250.50 '), '1250.5');
    expect(n('1,234,567'), '1234567');
    for (final malo in [
      '12,50',
      '-5',
      '1e5',
      '1.005',
      '',
      'dos',
      '1.',
      '1,23,456',
    ]) {
      expect(n(malo), isNull, reason: malo);
    }
    expect('${leerNumero('2.125', decimales: 3)}', '2.125');
    expect(leerNumero('0'), isNull);
    expect(leerNumero('0', cero: true), Decimal.zero);
    expect(leerNumero('1000000000'), isNull);
  });
}
