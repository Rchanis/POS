/// Un monto en quetzales, guardado en centavos para no perder precisión.
class Dinero implements Comparable<Dinero> {
  const Dinero(this.centavos);

  /// Lee un monto escrito en quetzales ("12.5" → Q12.50). Devuelve null si no es un monto válido.
  static Dinero? leer(String texto) {
    final limpio = texto.trim().replaceAll(',', '').replaceAll('Q', '');
    final coincide = RegExp(r'^(-?)(\d+)(?:\.(\d{0,2}))?$').firstMatch(limpio);
    if (coincide == null) return null;
    final enteros = int.parse(coincide.group(2)!);
    final decimales = int.parse((coincide.group(3) ?? '').padRight(2, '0'));
    final centavos = enteros * 100 + decimales;
    return Dinero(coincide.group(1) == '-' ? -centavos : centavos);
  }

  /// Convierte el número que manda la API (quetzales con hasta 2 decimales).
  factory Dinero.deQuetzales(num quetzales) => Dinero((quetzales * 100).round());

  static const cero = Dinero(0);

  final int centavos;

  /// El monto en quetzales para mandarlo a la API.
  double get quetzales => centavos / 100;

  bool get esCero => centavos == 0;
  bool get esNegativo => centavos < 0;

  Dinero operator +(Dinero otro) => Dinero(centavos + otro.centavos);
  Dinero operator -(Dinero otro) => Dinero(centavos - otro.centavos);
  Dinero operator -() => Dinero(-centavos);
  bool operator <(Dinero otro) => centavos < otro.centavos;
  bool operator <=(Dinero otro) => centavos <= otro.centavos;
  bool operator >(Dinero otro) => centavos > otro.centavos;
  bool operator >=(Dinero otro) => centavos >= otro.centavos;

  @override
  int compareTo(Dinero otro) => centavos.compareTo(otro.centavos);

  @override
  bool operator ==(Object other) => other is Dinero && other.centavos == centavos;

  @override
  int get hashCode => centavos.hashCode;

  @override
  String toString() => 'Q${(centavos / 100).toStringAsFixed(2)}';
}
