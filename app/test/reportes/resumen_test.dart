import 'package:flutter_test/flutter_test.dart';
import 'package:pos/reportes/reportes.dart';

/// Ticket 41: los periodos de Reportes y el Resumen de ventas como texto para WhatsApp.
void main() {
  // Miércoles 16 de diciembre de 2026.
  final hoy = DateTime(2026, 12, 16);

  test('cada periodo es un rango de días, con la semana de lunes a hoy', () {
    expect(Periodo.hoy.rango(hoy), (DateTime(2026, 12, 16), DateTime(2026, 12, 16)));
    expect(Periodo.ayer.rango(hoy), (DateTime(2026, 12, 15), DateTime(2026, 12, 15)));
    expect(Periodo.estaSemana.rango(hoy), (DateTime(2026, 12, 14), DateTime(2026, 12, 16)));
    expect(Periodo.esteMes.rango(hoy), (DateTime(2026, 12, 1), DateTime(2026, 12, 16)));
    expect(Periodo.mesPasado.rango(hoy), (DateTime(2026, 11, 1), DateTime(2026, 11, 30)));
    expect(Periodo.mesPasado.rango(DateTime(2027, 1, 5)), (DateTime(2026, 12, 1), DateTime(2026, 12, 31)));
  });

  test('el resumen como texto lleva netas, métodos y lo cobrado de Fiados aparte', () {
    final resumen = ResumenVentas.deJson({
      'desde': '2026-12-15', 'hasta': '2026-12-15', 'ventas': 180, 'devoluciones': 50, 'ventasNetas': 130, 'numeroDeVentas': 3,
      'porMetodo': [
        {'metodo': 'Efectivo', 'total': 100},
        {'metodo': 'Fiado', 'total': 30},
      ],
      'cobradoDeFiados': 20, 'sinSincronizar': <Object?>[],
    });

    expect(resumen.comoTexto('Ferretería El Clavo'), '''*Resumen de ventas*
Ferretería El Clavo
15/12/2026

Ventas: Q180.00
Devoluciones: -Q50.00
*Ventas netas: Q130.00*
Número de Ventas: 3

Efectivo: Q100.00
Fiado: Q30.00

Cobrado de Fiados: Q20.00''');
  });
}
