import 'dinero.dart';
import 'redondeo.dart';

/// Cuánto de un Producto, en milésimas de su Unidad de medida (hasta 3 decimales, sin errores de redondeo).
class Cantidad implements Comparable<Cantidad> {
  const Cantidad(this.milesimas);

  factory Cantidad.entera(int unidades) => Cantidad(unidades * 1000);

  /// Convierte el número que manda la API.
  factory Cantidad.deNumero(num valor) => Cantidad((valor * 1000).round());

  static const cero = Cantidad(0);

  final int milesimas;

  /// La Cantidad como número, para mandarla a la API.
  double get valor => milesimas / 1000;

  bool get esCero => milesimas == 0;
  bool get esNegativa => milesimas < 0;

  Cantidad operator +(Cantidad otra) => Cantidad(milesimas + otra.milesimas);
  Cantidad operator -(Cantidad otra) => Cantidad(milesimas - otra.milesimas);
  Cantidad operator -() => Cantidad(-milesimas);
  bool operator <(Cantidad otra) => milesimas < otra.milesimas;
  bool operator <=(Cantidad otra) => milesimas <= otra.milesimas;
  bool operator >(Cantidad otra) => milesimas > otra.milesimas;

  @override
  int compareTo(Cantidad otra) => milesimas.compareTo(otra.milesimas);

  @override
  bool operator ==(Object other) => other is Cantidad && other.milesimas == milesimas;

  @override
  int get hashCode => milesimas.hashCode;

  @override
  String toString() => 'Cantidad(${valor.toString()})';
}

/// Para qué sirve convertir entre unidades estándar: solo dentro de la misma dimensión.
enum Dimension { conteo, longitud, peso, volumen }

/// Una Unidad de medida: predefinida (con conversión estándar) o propia del Negocio.
class Unidad {
  const Unidad._({
    required this.codigo,
    required this.nombre,
    required this.plural,
    required this.decimales,
    this.dimension,
    this.factor,
  });

  /// Unidad de medida propia del Negocio (porción, bandeja, caja…). No tiene conversión estándar.
  factory Unidad.propia({required String codigo, required String nombre, required String plural, required int decimales}) {
    if (decimales < 0 || decimales > 3) throw ArgumentError.value(decimales, 'decimales', 'debe ser de 0 a 3');
    return Unidad._(codigo: codigo, nombre: nombre, plural: plural, decimales: decimales);
  }

  factory Unidad.deJson(Map<String, Object?> j) =>
      Unidades.porCodigo(j['codigo'] as String) ??
      Unidad.propia(
        codigo: j['codigo'] as String,
        nombre: j['nombre'] as String,
        plural: j['plural'] as String,
        decimales: j['decimales'] as int,
      );

  /// Abreviatura de hasta 3 caracteres, la que sale en el Ticket ("lb", "m", "pza").
  final String codigo;
  final String nombre;
  final String plural;

  /// Cuántos decimales acepta una Cantidad en esta unidad (0 a 3).
  final int decimales;

  final Dimension? dimension;

  /// Cuántas unidades de referencia de su dimensión hay en una de esta (metro, kilo, litro, pieza).
  final double? factor;

  bool get esPredefinida => dimension != null;

  /// Si la Cantidad no tiene más decimales de los que acepta la unidad.
  bool acepta(Cantidad cantidad) => cantidad.milesimas % _paso == 0;

  int get _paso => const [1000, 100, 10, 1][decimales];

  Map<String, Object?> aJson() => {'codigo': codigo, 'nombre': nombre, 'plural': plural, 'decimales': decimales};

  @override
  bool operator ==(Object other) => other is Unidad && other.codigo == codigo;

  @override
  int get hashCode => codigo.hashCode;

  @override
  String toString() => codigo;
}

/// Las Unidades de medida predefinidas, con sus conversiones estándar.
abstract final class Unidades {
  static const _libraEnKilos = 0.45359237;
  static const _galonEnLitros = 3.785411784;

  static const predefinidas = <Unidad>[
    Unidad._(codigo: 'pza', nombre: 'pieza', plural: 'piezas', decimales: 0, dimension: Dimension.conteo, factor: 1),
    Unidad._(codigo: 'm', nombre: 'metro', plural: 'metros', decimales: 2, dimension: Dimension.longitud, factor: 1),
    Unidad._(codigo: 'cm', nombre: 'centímetro', plural: 'centímetros', decimales: 0, dimension: Dimension.longitud, factor: 0.01),
    Unidad._(codigo: 'pie', nombre: 'pie', plural: 'pies', decimales: 2, dimension: Dimension.longitud, factor: 0.3048),
    Unidad._(codigo: 'plg', nombre: 'pulgada', plural: 'pulgadas', decimales: 2, dimension: Dimension.longitud, factor: 0.0254),
    Unidad._(codigo: 'kg', nombre: 'kilo', plural: 'kilos', decimales: 3, dimension: Dimension.peso, factor: 1),
    Unidad._(codigo: 'lb', nombre: 'libra', plural: 'libras', decimales: 3, dimension: Dimension.peso, factor: _libraEnKilos),
    Unidad._(codigo: 'oz', nombre: 'onza', plural: 'onzas', decimales: 2, dimension: Dimension.peso, factor: _libraEnKilos / 16),
    Unidad._(codigo: 'g', nombre: 'gramo', plural: 'gramos', decimales: 0, dimension: Dimension.peso, factor: 0.001),
    Unidad._(codigo: 'qq', nombre: 'quintal', plural: 'quintales', decimales: 3, dimension: Dimension.peso, factor: 100 * _libraEnKilos),
    Unidad._(codigo: 'l', nombre: 'litro', plural: 'litros', decimales: 3, dimension: Dimension.volumen, factor: 1),
    Unidad._(codigo: 'gal', nombre: 'galón', plural: 'galones', decimales: 3, dimension: Dimension.volumen, factor: _galonEnLitros),
  ];

  /// La unidad predefinida con ese código, o null. Acepta también "pulg" para la pulgada.
  static Unidad? porCodigo(String codigo) {
    final buscado = codigo == 'pulg' ? 'plg' : codigo;
    for (final u in predefinidas) {
      if (u.codigo == buscado) return u;
    }
    return null;
  }
}

/// Unidad opcional de un Producto para ver y contar sus Existencias ("caja" de 50 lb).
class UnidadDeAlmacen {
  const UnidadDeAlmacen({required this.nombre, required this.plural, required this.equivalencia});

  factory UnidadDeAlmacen.deJson(Map<String, Object?> j) => UnidadDeAlmacen(
        nombre: j['nombre'] as String,
        plural: j['plural'] as String,
        equivalencia: (j['equivalencia'] as num).toDouble(),
      );

  final String nombre;
  final String plural;

  /// Cuántas Unidades base hay en una.
  final double equivalencia;

  Map<String, Object?> aJson() => {'nombre': nombre, 'plural': plural, 'equivalencia': equivalencia};
}

/// El módulo Medidas: conversiones, decimales permitidos, formato y venta por monto. Puro.
abstract final class Medidas {
  /// Cuántas [a] hay en una [de] por conversión estándar, o null si no se pueden convertir.
  static double? equivalenciaEstandar(Unidad de, Unidad a) {
    if (de.dimension == null || de.dimension != a.dimension) return null;
    return de.factor! / a.factor!;
  }

  /// Lee una Cantidad escrita en [unidad]. Null si no es número, es negativa o trae más decimales de los permitidos.
  static Cantidad? leerCantidad(String texto, Unidad unidad) {
    final coincide = RegExp(r'^(\d+)(?:\.(\d*))?$').firstMatch(texto.trim());
    if (coincide == null) return null;
    final decimales = coincide.group(2) ?? '';
    if (decimales.replaceAll(RegExp(r'0+$'), '').length > unidad.decimales) return null;
    final milesimas = int.parse(coincide.group(1)!) * 1000 + int.parse(decimales.padRight(3, '0').substring(0, 3));
    return Cantidad(milesimas);
  }

  /// Pasa una Cantidad en una unidad con [equivalencia] (Presentación, almacén, compra) a la Unidad base,
  /// redondeada a los decimales de la Unidad base.
  static Cantidad aBase(Cantidad cantidad, double equivalencia, Unidad base) =>
      _redondear((cantidad.milesimas * equivalencia).round(), base);

  /// Cuántas unidades de [equivalencia] hay en una Cantidad en Unidad base.
  static double deBase(Cantidad enBase, double equivalencia) => enBase.milesimas / 1000 / equivalencia;

  /// "3 cajas y 12 lb": las unidades de almacén enteras y el resto en Unidad base.
  /// Un Conteo en Unidad de almacén + base ("3 cajas y 5 pza"), en Unidad base.
  static Cantidad contadoEnBase({double? enAlmacen, double? enBase, UnidadDeAlmacen? almacen}) =>
      Cantidad.deNumero((enAlmacen ?? 0) * (almacen?.equivalencia ?? 0) + (enBase ?? 0));

  static String formatoAlmacen(Cantidad enBase, Unidad base, UnidadDeAlmacen almacen) {
    final porUnidad = (almacen.equivalencia * 1000).round();
    if (enBase.esNegativa || porUnidad <= 0) return formato(enBase, base);
    final enteras = enBase.milesimas ~/ porUnidad;
    final resto = Cantidad(enBase.milesimas - enteras * porUnidad);
    if (enteras == 0) return formato(resto, base);
    final parteAlmacen = '$enteras ${enteras == 1 ? almacen.nombre : almacen.plural}';
    return resto.esCero ? parteAlmacen : '$parteAlmacen y ${formato(resto, base)}';
  }

  /// Venta por monto: Cantidad = monto ÷ precio, redondeada a los decimales de la unidad.
  static Cantidad cantidadPorMonto(Dinero monto, Dinero precio, Unidad unidad) =>
      _redondear(dividirRedondeando(monto.centavos * 1000, precio.centavos), unidad);

  /// "2.5 m", "0.714 lb", "3 pza".
  static String formato(Cantidad cantidad, Unidad unidad) => '${formatoNumero(cantidad)} ${unidad.codigo}';

  /// La Cantidad como número, sin ceros de más ("2.5", "3").
  static String formatoNumero(Cantidad cantidad) {
    final texto = (cantidad.milesimas.abs() / 1000).toStringAsFixed(3).replaceAll(RegExp(r'\.?0+$'), '');
    return cantidad.esNegativa ? '-$texto' : texto;
  }

  static Cantidad _redondear(int milesimas, Unidad unidad) {
    final paso = unidad._paso;
    return Cantidad(dividirRedondeando(milesimas, paso) * paso);
  }
}
