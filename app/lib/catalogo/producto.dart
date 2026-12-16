import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';

/// Otra forma de vender un Producto, con su unidad, Equivalencia (en Unidades base), precio y código.
class Presentacion {
  const Presentacion({
    required this.id,
    required this.unidad,
    required this.equivalencia,
    required this.precio,
    this.nombre,
    this.codigo,
  });

  factory Presentacion.deJson(Map<String, Object?> j) => Presentacion(
        id: j['id'] as String,
        nombre: j['nombre'] as String?,
        unidad: Unidad.deJson(j['unidad'] as Map<String, Object?>),
        equivalencia: (j['equivalencia'] as num).toDouble(),
        precio: Dinero.deQuetzales(j['precio'] as num),
        codigo: j['codigo'] as String?,
      );

  final String id;
  final String? nombre;
  final Unidad unidad;
  final double equivalencia;
  final Dinero precio;
  final String? codigo;

  Map<String, Object?> aJson() => {
        'id': id,
        'nombre': nombre,
        'unidad': unidad.aJson(),
        'equivalencia': equivalencia,
        'precio': precio.quetzales,
        'codigo': codigo,
      };
}

/// Una forma de vender un Producto: su Unidad base o una de sus Presentaciones.
class FormaDeVenta {
  const FormaDeVenta({
    required this.producto,
    required this.unidad,
    required this.equivalencia,
    required this.precio,
    this.presentacion,
  });

  final Producto producto;
  final Presentacion? presentacion;
  final Unidad unidad;

  /// Cuántas Unidades base hay en una unidad de esta forma (1 para la Unidad base).
  final double equivalencia;
  final Dinero precio;

  bool get esBase => presentacion == null;

  /// El código de barras de esta forma: el del Producto en la Unidad base, el de la Presentación si no.
  String? get codigo => esBase ? producto.codigo : presentacion!.codigo;

  /// El nombre de la Presentación ("Pieza de 6 m"); null en la Unidad base o una Presentación sin nombre,
  /// que la pantalla muestra como "Por metro".
  String? get nombrePropio => presentacion?.nombre;

  /// El precio sugerido (precio base × Equivalencia) si el precio de la Presentación es distinto; si no, null.
  Dinero? get precioNormal {
    final base = producto.precio;
    if (esBase || base == null) return null;
    final sugerido = Precio.sugeridoPresentacion(base, equivalencia);
    return sugerido == precio ? null : sugerido;
  }
}

/// Un Producto como lo manda la API y como se guarda en la base local de la Caja.
class Producto {
  const Producto({
    required this.id,
    required this.nombre,
    required this.unidadBase,
    this.precio,
    this.codigo,
    this.presentaciones = const [],
    this.unidadAlmacen,
    this.precioAlVender = false,
    this.precioSugerido,
    this.categoriaId,
    this.color,
    this.foto,
    this.existencias = Cantidad.cero,
    this.costo,
    this.llevaExistencias = true,
    this.altaRapida = false,
  });

  factory Producto.deJson(Map<String, Object?> j) => Producto(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        unidadBase: Unidad.deJson(j['unidadBase'] as Map<String, Object?>),
        precio: j['precio'] == null ? null : Dinero.deQuetzales(j['precio'] as num),
        codigo: j['codigo'] as String?,
        presentaciones: [
          for (final p in (j['presentaciones'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            Presentacion.deJson(p),
        ],
        unidadAlmacen: j['unidadAlmacen'] == null
            ? null
            : UnidadDeAlmacen.deJson(j['unidadAlmacen'] as Map<String, Object?>),
        precioAlVender: j['precioAlVender'] as bool? ?? false,
        precioSugerido: j['precioSugerido'] == null ? null : Dinero.deQuetzales(j['precioSugerido'] as num),
        categoriaId: j['categoriaId'] as String?,
        color: j['color'] as String?,
        foto: j['foto'] as String?,
        existencias: Cantidad.deNumero(j['existencias'] as num? ?? 0),
        costo: (j['costo'] as num?)?.toDouble(),
        llevaExistencias: j['llevaExistencias'] as bool? ?? true,
        altaRapida: j['altaRapida'] as bool? ?? false,
      );

  /// Creado con Alta rápida; sale en "Por completar" hasta que el Dueño lo edita.
  final bool altaRapida;

  final String id;
  final String nombre;
  final Unidad unidadBase;

  /// Precio por Unidad base, con IVA incluido.
  final Dinero? precio;

  /// Código de barras de la Unidad base.
  final String? codigo;
  final List<Presentacion> presentaciones;
  final UnidadDeAlmacen? unidadAlmacen;

  /// El Cajero escribe el total de la línea al agregarlo, partiendo de [precioSugerido] si hay.
  final bool precioAlVender;
  final Dinero? precioSugerido;

  final String? categoriaId;

  /// Color del botón ("#E53935").
  final String? color;

  /// Foto del botón, en base64.
  final String? foto;

  /// Existencias en Unidad base; pueden ser negativas.
  final Cantidad existencias;

  /// Costo promedio por Unidad base. Solo llega al Dueño; la Caja nunca lo baja.
  final double? costo;

  final bool llevaExistencias;

  /// "60 m", o "3 cajas y 12 lb" si tiene Unidad de almacén.
  String get existenciasComoTexto => unidadAlmacen == null
      ? Medidas.formato(existencias, unidadBase)
      : Medidas.formatoAlmacen(existencias, unidadBase, unidadAlmacen!);

  /// Las unidades en que puede llegar una Entrada: la base, las de sus Presentaciones y las estándar convertibles.
  List<(Unidad, double)> get unidadesDeEntrada {
    final unidades = <(Unidad, double)>[(unidadBase, 1)];
    for (final p in presentaciones) {
      if (!unidades.any((u) => u.$1.codigo == p.unidad.codigo)) unidades.add((p.unidad, p.equivalencia));
    }
    for (final u in Unidades.predefinidas) {
      final equivalencia = Medidas.equivalenciaEstandar(u, unidadBase);
      if (equivalencia != null && !unidades.any((x) => x.$1.codigo == u.codigo)) unidades.add((u, equivalencia));
    }
    return unidades;
  }

  /// Las formas de venderlo: primero la Unidad base y luego sus Presentaciones.
  List<FormaDeVenta> get formasDeVenta => [
        if (precio != null && !precioAlVender) FormaDeVenta(producto: this, unidad: unidadBase, equivalencia: 1, precio: precio!),
        for (final p in presentaciones)
          FormaDeVenta(producto: this, presentacion: p, unidad: p.unidad, equivalencia: p.equivalencia, precio: p.precio),
      ];

  /// Los códigos de barras del Producto y de sus Presentaciones.
  List<String> get codigos => [
        if (codigo case final c? when c.isNotEmpty) c,
        for (final p in presentaciones)
          if (p.codigo case final c? when c.isNotEmpty) c,
      ];

  /// Un toque agrega 1: solo si se vende por pieza (sin decimales) y no tiene Presentaciones.
  bool get seAgregaConUnToque => !precioAlVender && presentaciones.isEmpty && unidadBase.decimales == 0;

  Map<String, Object?> aJson() => {
        'id': id,
        'nombre': nombre,
        'unidadBase': unidadBase.aJson(),
        'precio': precio?.quetzales,
        'codigo': codigo,
        'presentaciones': [for (final p in presentaciones) p.aJson()],
        'unidadAlmacen': unidadAlmacen?.aJson(),
        'precioAlVender': precioAlVender,
        'precioSugerido': precioSugerido?.quetzales,
        'categoriaId': categoriaId,
        'color': color,
        'foto': foto,
        'existencias': existencias.valor,
        'costo': costo,
        'llevaExistencias': llevaExistencias,
        'altaRapida': altaRapida,
      };
}
