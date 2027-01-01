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
}
