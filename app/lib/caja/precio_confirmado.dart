import 'package:decimal/decimal.dart';

import '../formato.dart';
import 'api.dart';
import 'caja.dart';
import 'lista_de_compras.dart';

/// Solo https, sin usuario, y con {codigo} después del servidor. Un "%" pegado cambiaría el código.
/// Como Busqueda en el servidor (PreciosConfirmados.cs); los casos están en ejemplos/busqueda.json.
final _forma = RegExp(
  r'^[Hh][Tt][Tt][Pp][Ss]://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?[/?]'
  r'[^\s\\\x00-\x1f\x7f]*(?<!%.?)\{codigo\}[^\s\\\x00-\x1f\x7f]*$',
);

/// Lo que se reemplaza por el código en la dirección de búsqueda.
const marcaDeCodigo = '{codigo}';

/// Si sirve como la dirección donde la persona busca un código en la página de un Proveedor.
bool busquedaValida(String direccion) =>
    direccion.length <= 500 && _forma.hasMatch(direccion);

/// La página de ese código, para abrirla en el navegador: la app nunca la consulta. El código va escapado, así que no
/// cambia el servidor ni la ruta. Nulo si la dirección o el código no sirven: "." y ".." moverían la ruta aun así.
Uri? enlaceDeBusqueda(String? direccion, String codigo) {
  if (direccion == null || !busquedaValida(direccion)) return null;
  if (RegExp(r'^\.*$').hasMatch(codigo)) return null;
  return Uri.tryParse(
    direccion.replaceAll(marcaDeCodigo, Uri.encodeComponent(codigo)),
  );
}

/// La que se le propone a un Proveedor que por su nombre es PriceSmart. Está probada a mano para Guatemala.
String? busquedaPropuesta(String nombre) =>
    paraBuscar(nombre).replaceAll(RegExp(r'\s'), '').contains('pricesmart')
    ? 'https://www.pricesmart.com/es-gt/producto/x/$marcaDeCodigo'
    : null;

/// Lo que alguien vio que cuesta algo con un Proveedor, sin comprarlo. No cambia el Costo ni el último precio.
class PrecioConfirmado {
  const PrecioConfirmado({
    required this.cosa,
    required this.proveedorId,
    required this.precio,
    required this.en,
    this.hasta,
  });

  factory PrecioConfirmado.deJson(Map<String, dynamic> json) =>
      PrecioConfirmado(
        cosa: cosaDeJson(json),
        proveedorId: json['proveedorId'] as String,
        precio: Decimal.parse(json['precio'] as String),
        en: DateTime.parse(json['en'] as String),
        hasta: switch (json['hasta']) {
          final String hasta => DateTime.parse(hasta),
          _ => null,
        },
      );

  /// Un Producto, o una línea de Encargo que no lo es.
  final Cosa cosa;
  final String proveedorId;
  final Decimal precio;
  final DateTime en;

  /// Cuándo una Entrada o un Viaje que llegó registró lo pagado: desde ahí ya no se usa.
  final DateTime? hasta;

  /// De los de una cosa en un Proveedor, con cuál se compara lo comprado: el último de antes de la compra que todavía
  /// se usaba. Los casos están en ejemplos/precio-confirmado.json; en el servidor es AlComprar.
  static PrecioConfirmado? alComprar(
    Iterable<PrecioConfirmado> confirmados,
    DateTime compradoEn,
  ) => confirmados
      .where(
        (c) =>
            !c.en.isAfter(compradoEn) && (c.hasta?.isAfter(compradoEn) ?? true),
      )
      .lastOrNull;

  Map<String, dynamic> aJson() => {
    ...cosaAJson(cosa),
    'proveedorId': proveedorId,
    'precio': '$precio',
    'en': en.toIso8601String(),
    'hasta': hasta?.toIso8601String(),
  };
}

/// La parte de la [Caja] que lleva los precios confirmados. Es parte de los Códigos del proveedor: se ve cuando ellos.
/// Bajan con la Lista de compras.
class ConfirmadosDeCaja {
  ConfirmadosDeCaja(this._caja);

  final Caja _caja;

  Iterable<PrecioConfirmado> _de(Cosa cosa, String? proveedorId) =>
      _caja.codigos.seVen
      ? (_caja.compras.datos?.confirmados ?? const <PrecioConfirmado>[]).where(
          (c) => c.cosa == cosa && c.proveedorId == proveedorId,
        )
      : const [];

  /// Con el que se compara lo que se compre ahora. Deja de usarse al registrar un precio pagado en ese Proveedor; si esa
  /// compra del Viaje abierto se deshace, vuelve.
  PrecioConfirmado? vigente(Cosa cosa, String? proveedorId) {
    final ultimo = _de(cosa, proveedorId).lastOrNull;
    if (ultimo == null || ultimo.hasta != null) return null;
    final pagado = _caja.compras
        .pagadoEn(cosa, ultimo.proveedorId)
        .any((en) => !en.isBefore(ultimo.en));
    return pagado ? null : ultimo;
  }

  /// Con el que se compara algo ya comprado.
  PrecioConfirmado? alComprar(
    Cosa cosa,
    String? proveedorId,
    DateTime compradoEn,
  ) => PrecioConfirmado.alComprar(_de(cosa, proveedorId), compradoEn);

  /// Pide conexión.
  Future<void> confirmar(Cosa cosa, String proveedorId, Decimal precio) =>
      _caja.compras.confirmarPrecio(cosa, proveedorId, precio);
}

/// La parte de la API de los precios confirmados. Solo el Dueño, con los Códigos del proveedor encendidos.
abstract interface class ApiDeConfirmados {
  Future<PrecioConfirmado> confirmarPrecio(
    Usuario usuario,
    Cosa cosa,
    String proveedorId,
    Decimal precio,
  );
}

/// La parte de [ApiDeConfirmados] de ApiHttp.
mixin ApiDeConfirmadosHttp implements ApiDeConfirmados {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<PrecioConfirmado> confirmarPrecio(
    Usuario usuario,
    Cosa cosa,
    String proveedorId,
    Decimal precio,
  ) async {
    final de = switch (cosa.productoId) {
      final productoId? => 'productos/$productoId',
      null => 'encargos/${cosa.encargoId}/lineas/${cosa.lineaId}',
    };
    return PrecioConfirmado.deJson(
      await delNegocio(
        usuario,
        'POST',
        '$de/precios-confirmados/$proveedorId',
        {'precio': '$precio'},
      ) as Map<String, dynamic>,
    );
  }
}
