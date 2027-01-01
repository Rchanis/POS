import 'package:decimal/decimal.dart';

import 'api.dart';

/// A quien el Negocio le compra.
class Proveedor {
  const Proveedor({
    required this.id,
    required this.nombre,
    this.telefono = '',
    this.nota = '',
    this.busqueda,
  });

  factory Proveedor.deJson(Map<String, dynamic> json) => Proveedor(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    telefono: json['telefono'] as String,
    nota: json['nota'] as String,
    busqueda: json['busqueda'] as String?,
  );

  final String id;
  final String nombre;
  final String telefono;
  final String nota;

  /// La dirección para buscar un código en su página (ver enlaceDeBusqueda); nula si no tiene o si no se ven los
  /// Códigos del proveedor. Al guardar, nula no la cambia y vacía la quita.
  final String? busqueda;

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'telefono': telefono,
    'nota': nota,
    'busqueda': busqueda,
  };
}

/// Lo que un Producto tiene con uno de sus Proveedores.
class ProveedorDeProducto {
  const ProveedorDeProducto({
    required this.productoId,
    required this.proveedorId,
    required this.habitual,
    this.ultimoPrecio,
    this.ultimoPrecioFecha,
  });

  factory ProveedorDeProducto.deJson(Map<String, dynamic> json) =>
      ProveedorDeProducto(
        productoId: json['productoId'] as String,
        proveedorId: json['proveedorId'] as String,
        habitual: json['habitual'] as bool,
        ultimoPrecio: _decimal(json['ultimoPrecio']),
        ultimoPrecioFecha: switch (json['ultimoPrecioFecha']) {
          final String dia => DateTime.parse(dia),
          _ => null,
        },
      );

  final String productoId;
  final String proveedorId;
  final bool habitual;

  /// Los dos son nulos si todavía no se le ha comprado.
  final Decimal? ultimoPrecio;
  final DateTime? ultimoPrecioFecha;

  Map<String, dynamic> aJson() => {
    'productoId': productoId,
    'proveedorId': proveedorId,
    'habitual': habitual,
    'ultimoPrecio': ultimoPrecio?.toString(),
    'ultimoPrecioFecha': ultimoPrecioFecha?.toIso8601String(),
  };
}

/// Cuánto hay de un Producto y su Costo promedio.
class Existencias {
  const Existencias({
    required this.productoId,
    required this.cantidad,
    this.costo,
  });

  factory Existencias.deJson(Map<String, dynamic> json) => Existencias(
    productoId: json['productoId'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    costo: _decimal(json['costo']),
  );

  final String productoId;
  final Decimal cantidad;
  final Decimal? costo;
}

class LineaDeEntrada {
  const LineaDeEntrada({
    required this.productoId,
    required this.cantidad,
    required this.costo,
  });

  factory LineaDeEntrada.deJson(Map<String, dynamic> json) => LineaDeEntrada(
    productoId: json['productoId'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    costo: _decimal(json['costo']),
  );

  final String productoId;
  final Decimal cantidad;

  /// De cada uno. Nulo si llegó en un Viaje y todavía no se sabe.
  final Decimal? costo;

  /// Al centavo, redondeado hasta el final de la línea.
  Decimal? get total => switch (costo) {
    final costo? => (cantidad * costo).round(scale: 2),
    null => null,
  };

  Map<String, dynamic> aJson() => {
    'productoId': productoId,
    'cantidad': '$cantidad',
    'costo': costo?.toString(),
  };
}

/// Mercadería que llegó.
class Entrada {
  const Entrada({
    required this.id,
    required this.fecha,
    required this.deQuien,
    required this.nota,
    required this.lineas,
  });

  factory Entrada.deJson(Map<String, dynamic> json) => Entrada(
    id: json['id'] as String,
    fecha: DateTime.parse(json['fecha'] as String),
    deQuien: json['deQuien'] as String,
    nota: json['nota'] as String,
    lineas: [
      for (final l in json['lineas'] as List)
        LineaDeEntrada.deJson(l as Map<String, dynamic>),
    ],
  );

  final String id;

  /// Solo el día.
  final DateTime fecha;

  /// Al leerla, el texto libre o el nombre del Proveedor; al registrarla, solo texto libre.
  final String deQuien;
  final String nota;
  final List<LineaDeEntrada> lineas;

  /// Sin contar lo que no tiene costo.
  Decimal get total =>
      lineas.fold(Decimal.zero, (t, l) => t + (l.total ?? Decimal.zero));

  int get sinCosto => lineas.where((l) => l.costo == null).length;
}

/// Algo que llegó en un Viaje sin que se supiera cuánto costó: una línea de una Entrada, o algo apartado de un Encargo.
class SinCosto {
  const SinCosto({
    required this.nombre,
    required this.cantidad,
    required this.deQuien,
    required this.fecha,
    this.entradaId,
    this.numero,
    this.encargoId,
    this.lineaId,
  });

  factory SinCosto.deJson(Map<String, dynamic> json) => SinCosto(
    nombre: json['nombre'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    deQuien: json['deQuien'] as String,
    fecha: DateTime.parse(json['fecha'] as String),
    entradaId: json['entradaId'] as String?,
    numero: json['numero'] as int?,
    encargoId: json['encargoId'] as String?,
    lineaId: json['lineaId'] as String?,
  );

  final String nombre;
  final Decimal cantidad;

  /// Vacío si se compró sin Proveedor.
  final String deQuien;
  final DateTime fecha;

  /// Con [numero], si entró a Existencias.
  final String? entradaId;
  final int? numero;

  /// Con [lineaId], si es de un Encargo.
  final String? encargoId;
  final String? lineaId;
}

/// La parte de la API con precios de compra. Solo el Dueño, y toda pide conexión.
abstract interface class ApiInventario {
  /// Las más nuevas primero.
  Future<List<Entrada>> entradas(Usuario usuario);

  /// Repetirla con el mismo id no suma dos veces. [proveedorId] pide Compras encendida.
  Future<Entrada> registrarEntrada(
    Usuario usuario,
    Entrada entrada, {
    String? proveedorId,
  });

  Future<List<SinCosto>> sinCosto(Usuario usuario);

  /// Repetir el mismo costo no cambia nada; con otro, se rechaza.
  Future<void> completarCosto(Usuario usuario, SinCosto linea, Decimal costo);

  /// De los Productos que ya tuvieron algún movimiento.
  Future<List<Existencias>> existencias(Usuario usuario);

  /// Por nombre. Lo que sigue pide Compras encendida.
  Future<List<Proveedor>> proveedores(Usuario usuario);

  /// Lo crea o lo corrige, y devuelve cómo quedaron todos.
  Future<List<Proveedor>> guardarProveedor(
    Usuario usuario,
    Proveedor proveedor,
  );

  /// De todos los Productos.
  Future<List<ProveedorDeProducto>> proveedoresDeProductos(Usuario usuario);

  /// Devuelve cómo quedaron todos.
  Future<List<ProveedorDeProducto>> agregarProveedorDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
  );

  /// Devuelve cómo quedaron todos.
  Future<List<ProveedorDeProducto>> ponerProveedorHabitual(
    Usuario usuario,
    String productoId,
    String proveedorId,
  );
}

Decimal? _decimal(Object? texto) =>
    texto == null ? null : Decimal.parse(texto as String);
