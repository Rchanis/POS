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

/// Lo que escribió una persona: "1250.5", "1,250.50" o "Q1,250.50". Nulo si no es un número
/// sin signo con a lo más [decimales]; una coma que no separa miles no se adivina.
Decimal? leerNumero(String texto, {int decimales = 2}) {
  final limpio = texto.trim().replaceFirst(RegExp(r'^[Qq]\s*'), '');
  final valido = RegExp(
    '^(\\d{1,9}|\\d{1,3}(,\\d{3}){1,2})(\\.\\d{1,$decimales})?\$',
  );
  return valido.hasMatch(limpio)
      ? Decimal.parse(limpio.replaceAll(',', ''))
      : null;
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
