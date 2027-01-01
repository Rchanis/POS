import 'package:decimal/decimal.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';

/// Lo de Entradas y Proveedores de ApiFalsa. Las reglas finas se prueban en el servidor.
mixin ApiInventarioFalsa implements ApiInventario {
  bool get conectada;
  Set<Funcion> get encendidas;

  List<Proveedor> susProveedores = [];
  List<ProveedorDeProducto> deProductos = [];
  List<Existencias> loQueHay = [];
  final registradas = <Entrada>[];
  final proveedorDe = <String, String?>{};

  /// La próxima Entrada se guarda, pero la respuesta no llega.
  bool perderRespuesta = false;

  /// Si no es nulo, registrar una Entrada se rechaza con este código.
  String? rechazoDeEntrada;

  /// Lo que se espera antes de contestar un cambio.
  Future<void>? demoraAlGuardar;

  @override
  Future<List<Entrada>> entradas(Usuario usuario) async {
    _revisar(usuario);
    return [...registradas.reversed];
  }

  @override
  Future<Entrada> registrarEntrada(
    Usuario usuario,
    Entrada entrada, {
    String? proveedorId,
  }) async {
    _revisar(usuario, compras: proveedorId != null);
    await demoraAlGuardar;
    if (rechazoDeEntrada case final codigo?) throw Rechazo(codigo);
    if (registradas.every((e) => e.id != entrada.id)) {
      registradas.add(
        Entrada(
          id: entrada.id,
          fecha: entrada.fecha,
          deQuien: proveedorId == null
              ? entrada.deQuien
              : susProveedores.firstWhere((p) => p.id == proveedorId).nombre,
          nota: entrada.nota,
          lineas: entrada.lineas,
        ),
      );
      proveedorDe[entrada.id] = proveedorId;
    }
    if (perderRespuesta) {
      perderRespuesta = false;
      throw const SinConexion();
    }
    return registradas.firstWhere((e) => e.id == entrada.id);
  }

  List<SinCosto> faltanCostos = [];

  /// Los costos que se completaron después, en orden.
  final completados = <(SinCosto, Decimal)>[];

  /// Si no es nulo, completar un costo se rechaza con este código.
  String? rechazoDeCosto;

  @override
  Future<List<SinCosto>> sinCosto(Usuario usuario) async {
    _revisar(usuario);
    return [...faltanCostos];
  }

  @override
  Future<void> completarCosto(
    Usuario usuario,
    SinCosto linea,
    Decimal costo,
  ) async {
    _revisar(usuario);
    if (rechazoDeCosto case final codigo?) throw Rechazo(codigo);
    completados.add((linea, costo));
    faltanCostos = [
      for (final l in faltanCostos)
        if (l != linea) l,
    ];
  }

  @override
  Future<List<Existencias>> existencias(Usuario usuario) async {
    _revisar(usuario);
    return loQueHay;
  }

  @override
  Future<List<Proveedor>> proveedores(Usuario usuario) async {
    _revisar(usuario, compras: true);
    return susProveedores;
  }

  @override
  Future<List<Proveedor>> guardarProveedor(
    Usuario usuario,
    Proveedor proveedor,
  ) async {
    _revisar(usuario, compras: true);
    await demoraAlGuardar;
    return susProveedores = [
      for (final p in susProveedores)
        if (p.id != proveedor.id) p,
      Proveedor(
        id: proveedor.id,
        nombre: proveedor.nombre,
        telefono: proveedor.telefono,
        nota: proveedor.nota,
        busqueda: switch (proveedor.busqueda) {
          '' => null,
          final nueva =>
            nueva ??
                susProveedores
                    .where((p) => p.id == proveedor.id)
                    .firstOrNull
                    ?.busqueda,
        },
      ),
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  @override
  Future<List<ProveedorDeProducto>> proveedoresDeProductos(
    Usuario usuario,
  ) async {
    _revisar(usuario, compras: true);
    return deProductos;
  }

  @override
  Future<List<ProveedorDeProducto>> agregarProveedorDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
  ) async {
    _revisar(usuario, compras: true);
    return deProductos = [
      ...deProductos,
      ProveedorDeProducto(
        productoId: productoId,
        proveedorId: proveedorId,
        habitual: deProductos.every((p) => p.productoId != productoId),
      ),
    ];
  }

  @override
  Future<List<ProveedorDeProducto>> ponerProveedorHabitual(
    Usuario usuario,
    String productoId,
    String proveedorId,
  ) async {
    _revisar(usuario, compras: true);
    return deProductos = [
      for (final p in deProductos)
        ProveedorDeProducto(
          productoId: p.productoId,
          proveedorId: p.proveedorId,
          habitual: p.productoId == productoId
              ? p.proveedorId == proveedorId
              : p.habitual,
          ultimoPrecio: p.ultimoPrecio,
          ultimoPrecioFecha: p.ultimoPrecioFecha,
        ),
    ];
  }

  void _revisar(Usuario usuario, {bool compras = false}) {
    if (!conectada) throw const SinConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    if (compras && !encendidas.contains(Funcion.compras)) {
      throw const Rechazo('funcion_apagada');
    }
  }
}
