import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

/// Q1,234.50. El dinero es siempre [Decimal], nunca double.
String quetzales(Decimal monto) {
  final texto = monto.round(scale: 2).abs().toStringAsFixed(2);
  final conComas = texto.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+\.)'),
    (m) => '${m[1]},',
  );
  final negativo = monto.round(scale: 2) < Decimal.zero;
  return '${negativo ? '−' : ''}Q$conComas';
}

/// día/mes/año, en la hora del dispositivo.
String fecha(DateTime momento) =>
    DateFormat('dd/MM/yyyy').format(momento.toLocal());

/// Una Cantidad sin ceros de más: 2, 1.125.
String cantidad(Decimal numero) => '$numero';
