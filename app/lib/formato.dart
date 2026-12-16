import 'package:intl/intl.dart';

import 'dominio/dinero.dart';

/// Guatemala está siempre en -06:00 (no tiene horario de verano).
const desfaseGuatemala = Duration(hours: -6);

final _miles = NumberFormat('#,##0.00', 'en_US');
final _fecha = DateFormat('dd/MM/yyyy');
final _hora = DateFormat('h:mm a', 'en_US');

/// Q1,234.50
String formatoQuetzales(Dinero monto) {
  final texto = 'Q${_miles.format(monto.centavos.abs() / 100)}';
  return monto.esNegativo ? '-$texto' : texto;
}

/// La hora local de Guatemala de un instante.
DateTime enGuatemala(DateTime instante) => instante.toUtc().add(desfaseGuatemala);

/// 15/12/2026
String formatoFecha(DateTime instante) => _fecha.format(enGuatemala(instante));

/// 6:40 AM
String formatoHora(DateTime instante) => _hora.format(enGuatemala(instante));

/// 15/12 6:40 AM
String formatoDiaYHora(DateTime instante) =>
    '${DateFormat('dd/MM').format(enGuatemala(instante))} ${formatoHora(instante)}';
