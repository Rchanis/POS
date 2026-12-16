import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'documento.dart';

/// Un movimiento de la cuenta de un Cliente (Fiado, Abono, anulación, devolución) con el Saldo después.
class MovimientoCuenta {
  const MovimientoCuenta({required this.tipo, required this.monto, required this.saldoDespues, required this.fechaHora, this.numero});

  factory MovimientoCuenta.deJson(Map<String, Object?> j) => MovimientoCuenta(
        tipo: j['tipo'] as String,
        monto: Dinero.deQuetzales(j['monto'] as num),
        saldoDespues: Dinero.deQuetzales(j['saldoDespues'] as num),
        numero: j['numero'] as String?,
        fechaHora: DateTime.parse(j['fechaHora'] as String),
      );

  final String tipo;

  /// Positivo sube el Saldo (Fiado); negativo lo baja (Abono, devolución).
  final Dinero monto;
  final Dinero saldoDespues;
  final String? numero;
  final DateTime fechaHora;
}

/// El Estado de cuenta que se envía por WhatsApp: desde la última vez que el Saldo quedó en cero,
/// sin ir más atrás de 90 días y con no más de 10 movimientos; lo que queda fuera va como Saldo anterior.
abstract final class EstadoDeCuenta {
  static const _dias = 90;
  static const _maximo = 10;

  static Dinero saldo(List<MovimientoCuenta> movimientos) => movimientos.isEmpty ? Dinero.cero : movimientos.last.saldoDespues;

  /// Los movimientos que se envían, en orden.
  static List<MovimientoCuenta> aEnviar(List<MovimientoCuenta> movimientos, DateTime ahora) {
    var desde = movimientos.lastIndexWhere((m) => m.saldoDespues.esCero) + 1;
    final limite = ahora.subtract(const Duration(days: _dias));
    while (desde < movimientos.length && movimientos[desde].fechaHora.isBefore(limite)) {
      desde++;
    }
    if (movimientos.length - desde > _maximo) desde = movimientos.length - _maximo;
    return movimientos.sublist(desde);
  }

  static Documento documento({
    required String negocio,
    required String cliente,
    required List<MovimientoCuenta> movimientos,
    required DateTime ahora,
    required Textos t,
  }) {
    final enviados = aEnviar(movimientos, ahora);
    final antes = movimientos.length - enviados.length;
    final saldoAnterior = antes == 0 ? Dinero.cero : movimientos[antes - 1].saldoDespues;
    final saldoFinal = saldo(movimientos);
    return Documento(
      titulo: t.estadoDeCuentaDe(cliente),
      renglones: [
        RenglonTexto(negocio, negrita: true),
        RenglonTexto(t.estadoDeCuentaDe(cliente)),
        RenglonTexto('${formatoFecha(ahora)} ${formatoHora(ahora)}'),
        const RenglonSeparador(),
        if (!saldoAnterior.esCero) RenglonColumnas(t.saldoAnterior, formatoQuetzales(saldoAnterior)),
        for (final m in enviados)
          RenglonColumnas(
            '${formatoFecha(m.fechaHora)} ${t.tipoDeMovimientoDeCuenta(m.tipo)} ${m.numero ?? ''}'.trim(),
            '${m.monto.esNegativo ? '-' : '+'}${formatoQuetzales(m.monto.esNegativo ? -m.monto : m.monto)}',
          ),
        const RenglonSeparador(),
        if (saldoFinal.esNegativo)
          RenglonColumnas(t.saldoAFavor, formatoQuetzales(-saldoFinal), negrita: true)
        else
          RenglonColumnas(t.saldoMayusculas, formatoQuetzales(saldoFinal), negrita: true),
      ],
    );
  }
}
