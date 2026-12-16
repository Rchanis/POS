import 'package:flutter_test/flutter_test.dart';
import 'package:pos/documentos/estado_de_cuenta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/l10n/textos_es.dart';

/// Ticket 28: el Estado de cuenta que se envía por WhatsApp.
void main() {
  final t = TextosEs();
  final ahora = DateTime.utc(2026, 12, 16, 18);

  MovimientoCuenta mov(String tipo, num monto, num saldo, int haceDias, String numero) => MovimientoCuenta.deJson({
        'tipo': tipo,
        'monto': monto,
        'saldoDespues': saldo,
        'numero': numero,
        'fechaHora': ahora.subtract(Duration(days: haceDias)).toIso8601String(),
      });

  String texto(List<MovimientoCuenta> movimientos) => EstadoDeCuenta.documento(
        negocio: 'Ferretería El Clavo',
        cliente: 'Doña Rosa',
        movimientos: movimientos,
        ahora: ahora,
        t: t,
      ).comoTexto(columnas: 40);

  test('empieza después de la última vez que el Saldo quedó en cero y termina con el Saldo', () {
    final enviado = texto([
      mov('fiado', 50, 50, 30, 'C1-0001'),
      mov('abono', -50, 0, 20, 'C1-0002'),
      mov('fiado', 100, 100, 10, 'C1-0003'),
      mov('abono', -40, 60, 5, 'C1-0004'),
    ]);

    expect(enviado, isNot(contains('C1-0001')));
    expect(enviado, isNot(contains('C1-0002')));
    expect(enviado, contains('C1-0003'));
    expect(enviado, contains('C1-0004'));
    expect(enviado, contains('Doña Rosa'));
    expect(enviado, contains('SALDO'));
    expect(enviado, contains('Q60.00'));
  });

  test('no va más atrás de 90 días; lo anterior queda como Saldo anterior', () {
    final enviado = texto([
      mov('fiado', 80, 80, 120, 'C1-0001'),
      mov('fiado', 20, 100, 10, 'C1-0002'),
    ]);

    expect(enviado, isNot(contains('C1-0001')));
    expect(enviado, contains('Saldo anterior'));
    expect(enviado, contains('Q80.00'));
  });

  test('si es largo, el Saldo y los últimos 10 movimientos', () {
    final enviado = texto([for (var i = 1; i <= 15; i++) mov('fiado', 10, 10 * i, 30 - i, 'C1-${i.toString().padLeft(4, '0')}')]);

    expect(enviado, isNot(contains('C1-0005')));
    expect(enviado, contains('C1-0006'));
    expect(enviado, contains('C1-0015'));
    expect(enviado, contains('Saldo anterior'));
    expect(enviado, contains('Q50.00'));
  });

  test('un Saldo negativo es Saldo a favor', () {
    final enviado = texto([mov('fiado', 50, 50, 3, 'C1-0001'), mov('abono', -80, -30, 1, 'C1-0002')]);

    expect(enviado, contains('Saldo a favor'));
    expect(enviado, contains('Q30.00'));
  });

  test('el Saldo del Estado de cuenta es el del último movimiento', () {
    expect(EstadoDeCuenta.saldo([mov('fiado', 50, 50, 3, 'C1-0001')]), const Dinero(5000));
    expect(EstadoDeCuenta.saldo(const []), Dinero.cero);
  });
}
