import '../formato.dart';
import 'api.dart';
import 'api_inventario.dart';
import 'caja.dart';
import 'encargo.dart';
import 'lista_de_compras.dart';

/// El código con que un Proveedor conoce algo. Es texto tal cual, con sus ceros al inicio.
class CodigoEnProveedor {
  const CodigoEnProveedor(this.proveedorId, this.codigo);

  factory CodigoEnProveedor.deJson(Map<String, dynamic> json) =>
      CodigoEnProveedor(
        json['proveedorId'] as String,
        json['codigo'] as String,
      );

  /// Como en el servidor.
  static const largo = 50;

  final String proveedorId;
  final String codigo;

  Map<String, dynamic> aJson() => {
    'proveedorId': proveedorId,
    'codigo': codigo,
  };

  @override
  bool operator ==(Object other) =>
      other is CodigoEnProveedor &&
      other.proveedorId == proveedorId &&
      other.codigo == codigo;

  @override
  int get hashCode => Object.hash(proveedorId, codigo);
}

/// Cómo quedan al poner uno, o al quitarlo con nulo. Uno corregido queda en su lugar.
List<CodigoEnProveedor> conCodigo(
  List<CodigoEnProveedor> codigos,
  String proveedorId,
  String? codigo,
) {
  final nuevo = codigo == null ? null : CodigoEnProveedor(proveedorId, codigo);
  final estaba = codigos.any((c) => c.proveedorId == proveedorId);
  return [
    for (final c in codigos) ?(c.proveedorId == proveedorId ? nuevo : c),
    if (!estaba) ?nuevo,
  ];
}

/// Una empresa a la que se le compra de dos formas son dos Proveedores que empiezan con el mismo nombre.
/// Se compara la primera palabra de más de 3 letras, para que "La Torre" y "La Colonia" no se confundan.
bool mismaEmpresa(String nombre, String otro) {
  String? empresa(String nombre) =>
      paraBuscar(nombre)
          .split(RegExp(r'\s+'))
          .where((palabra) => palabra.length > 3)
          .firstOrNull;
  return empresa(nombre) != null && empresa(nombre) == empresa(otro);
}

/// La parte de la [Caja] que lleva los Códigos del proveedor. Los de un Producto bajan con la Lista de compras y los
/// de algo descrito, con su Encargo. Una [Cosa] es aquí un Producto o una línea que no lo es.
class CodigosDeCaja {
  CodigosDeCaja(this._caja);

  final Caja _caja;

  /// Solo el Dueño, con la Función encendida. Todo lo que muestre un código pregunta aquí.
  bool get seVen =>
      (_caja.usuario?.esDueno ?? false) &&
      _caja.encendida(Funcion.compras) &&
      _caja.encendida(Funcion.codigosDelProveedor);

  /// Los que pueden tener un código, por nombre.
  List<Proveedor> get proveedores => seVen
      ? _caja.compras.datos?.proveedores.proveedores ?? const []
      : const [];

  Proveedor? proveedor(String id) =>
      proveedores.where((p) => p.id == id).firstOrNull;

  List<CodigoEnProveedor> deProducto(String productoId) =>
      seVen ? _caja.compras.datos?.codigos[productoId] ?? const [] : const [];

  List<CodigoEnProveedor> de(Cosa cosa) => switch (cosa.productoId) {
    final productoId? => deProducto(productoId),
    null =>
      _caja.encargos.lista
              .where((e) => e.id == cosa.encargoId)
              .expand((e) => e.lineas)
              .where((l) => l.id == cosa.lineaId)
              .firstOrNull
              ?.codigos ??
          const [],
  };

  String? en(Cosa cosa, String proveedorId) =>
      de(cosa).where((c) => c.proveedorId == proveedorId).firstOrNull?.codigo;

  /// Si aquí no tiene código, el que tiene en otro Proveedor de la misma empresa. No está guardado: se puede cambiar.
  CodigoEnProveedor? propuesto(Cosa cosa, String proveedorId) {
    final aqui = proveedor(proveedorId);
    if (aqui == null || en(cosa, proveedorId) != null) return null;
    return de(cosa)
        .where(
          (c) => switch (proveedor(c.proveedorId)) {
            final otro? => mismaEmpresa(aqui.nombre, otro.nombre),
            null => false,
          },
        )
        .firstOrNull;
  }

  /// Otro Producto que ya tiene ese código en ese Proveedor. Se permite, pero puede ser un error al escribirlo.
  Producto? otroCon(Cosa cosa, String proveedorId, String codigo) {
    final este = CodigoEnProveedor(proveedorId, codigo.trim());
    return _caja.productos
        .where(
          (p) => p.id != cosa.productoId && deProducto(p.id).contains(este),
        )
        .firstOrNull;
  }

  /// Si lo [escrito] en un buscador es el nombre del Producto o un código suyo.
  bool coincide(Producto producto, String escrito) =>
      paraBuscar(producto.nombre).contains(paraBuscar(escrito)) ||
      encontradosPor(producto, escrito).isNotEmpty;

  /// Los códigos del Producto que son lo [escrito] o, con 3 letras o más, que empiezan así.
  List<CodigoEnProveedor> encontradosPor(Producto producto, String escrito) {
    final buscado = paraBuscar(escrito);
    return [
      for (final c in deProducto(producto.id))
        if (paraBuscar(c.codigo) case final codigo
            when codigo == buscado ||
                buscado.length > 2 && codigo.startsWith(buscado))
          c,
    ];
  }

  /// Vacío lo quita. Pide conexión.
  Future<void> guardar(Cosa cosa, String proveedorId, String escrito) {
    final codigo = escrito.trim().isEmpty ? null : escrito.trim();
    return cosa.productoId == null
        ? _caja.encargos.ponerCodigo(
            cosa.encargoId!,
            cosa.lineaId!,
            proveedorId,
            codigo,
          )
        : _caja.compras.ponerCodigo(cosa.productoId!, proveedorId, codigo);
  }
}

/// La parte de la API de los Códigos del proveedor. Solo el Dueño, con la Función encendida. Nulo lo quita.
abstract interface class ApiDeCodigos {
  Future<void> ponerCodigoDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
    String? codigo,
  );

  Future<Encargo> ponerCodigoDeLinea(
    Usuario usuario,
    String encargoId,
    String lineaId,
    String proveedorId,
    String? codigo,
  );
}

/// La parte de [ApiDeCodigos] de ApiHttp.
mixin ApiDeCodigosHttp implements ApiDeCodigos {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<void> ponerCodigoDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
    String? codigo,
  ) => delNegocio(
    usuario,
    'PUT',
    'productos/$productoId/codigos/$proveedorId',
    {'codigo': codigo},
  );

  @override
  Future<Encargo> ponerCodigoDeLinea(
    Usuario usuario,
    String encargoId,
    String lineaId,
    String proveedorId,
    String? codigo,
  ) async => Encargo.deJson(
    await delNegocio(
      usuario,
      'PUT',
      'encargos/$encargoId/lineas/$lineaId/codigos/$proveedorId',
      {'codigo': codigo},
    ) as Map<String, dynamic>,
  );
}
