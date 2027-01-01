import 'package:pos/caja/api.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/encargo.dart';

/// Lo de Códigos del proveedor de ApiFalsa. Las reglas finas se prueban en el servidor.
mixin ApiDeCodigosFalsa implements ApiDeCodigos {
  bool get conectada;
  Set<Funcion> get encendidas;
  List<Encargo> get anotados;
  set anotados(List<Encargo> encargos);

  /// Como los guarda el servidor, por id de Producto.
  Map<String, List<CodigoEnProveedor>> codigos = {};

  bool get conCodigos =>
      encendidas.containsAll({Funcion.compras, Funcion.codigosDelProveedor});

  @override
  Future<void> ponerCodigoDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
    String? codigo,
  ) async {
    _revisar(usuario);
    codigos = {
      ...codigos,
      productoId: conCodigo(codigos[productoId] ?? [], proveedorId, codigo),
    };
  }

  @override
  Future<Encargo> ponerCodigoDeLinea(
    Usuario usuario,
    String encargoId,
    String lineaId,
    String proveedorId,
    String? codigo,
  ) async {
    _revisar(usuario);
    final encargo = anotados.firstWhere((e) => e.id == encargoId);
    final nuevo = encargo.conLineas([
      for (final l in encargo.lineas)
        l.id == lineaId
            ? l.conCodigos(conCodigo(l.codigos, proveedorId, codigo))
            : l,
    ]);
    anotados = [for (final e in anotados) e.id == encargoId ? nuevo : e];
    return nuevo;
  }

  void _revisar(Usuario usuario) {
    if (!conectada) throw const SinConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    if (!conCodigos) throw const Rechazo('funcion_apagada');
  }
}
