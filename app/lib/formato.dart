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

/// día/mes/año y hora, en la hora del dispositivo.
String fechaHora(DateTime momento) =>
    DateFormat('dd/MM/yyyy HH:mm').format(momento.toLocal());

final _numero = RegExp(r'^(\d+|\d{1,3}(,\d{3})+)(\.\d+)?$');
final _maximo = Decimal.fromInt(1000000000);

/// Lo que escribió una persona: "1250.5", "1,250.50" o "Q1,250.50". Nulo si no es un número
/// mayor que cero (o cero, si se permite) con a lo más [decimales].
/// La coma solo separa miles: "12,5" no se adivina.
Decimal? leerNumero(String texto, {int decimales = 2, bool cero = false}) {
  final limpio = texto.trim().replaceFirst(RegExp(r'^[Qq]\s*'), '');
  if (!_numero.hasMatch(limpio)) return null;
  final numero = Decimal.parse(limpio.replaceAll(',', ''));
  final cabe =
      numero < _maximo &&
      numero.scale <= decimales &&
      (cero || numero > Decimal.zero);
  return cabe ? numero : null;
}

/// Para buscar sin que importen mayúsculas ni tildes.
String paraBuscar(String texto) {
  const con = 'áéíóúüñ', sin = 'aeiouun';
  var t = texto.trim().toLowerCase();
  for (var i = 0; i < con.length; i++) {
    t = t.replaceAll(con[i], sin[i]);
  }
  return t;
}

/// Una Cantidad sin ceros de más: 2, 1.125.
String cantidad(Decimal numero) => '$numero';
