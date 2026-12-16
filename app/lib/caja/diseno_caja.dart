import '../catalogo/producto.dart';

enum TipoDiseno { botones, lista }

enum TamanoBoton { chico, mediano, grande }

T _enumDe<T extends Enum>(List<T> valores, Object? codigo, T porOmision) {
  final buscado = (codigo as String?)?.toLowerCase();
  return valores.firstWhere((v) => v.name == buscado, orElse: () => porOmision);
}

String _codigo(Enum valor) => valor.name[0].toUpperCase() + valor.name.substring(1);

/// Una Categoría del Negocio, para filtrar los botones de la Caja.
class Categoria {
  const Categoria({required this.id, required this.nombre});

  factory Categoria.deJson(Map<String, Object?> j) => Categoria(id: j['id'] as String, nombre: j['nombre'] as String);

  final String id;
  final String nombre;

  Map<String, Object?> aJson() => {'id': id, 'nombre': nombre};
}

/// El Diseño de caja que el Dueño eligió para esta Caja: Botones con foto o Lista con buscador.
class DisenoCaja {
  const DisenoCaja({
    this.tipo = TipoDiseno.botones,
    this.tamano = TamanoBoton.mediano,
    this.mostrarExistencias = false,
    this.orden = const [],
  });

  factory DisenoCaja.deJson(Map<String, Object?>? j) => j == null
      ? const DisenoCaja()
      : DisenoCaja(
          tipo: _enumDe(TipoDiseno.values, j['tipo'], TipoDiseno.botones),
          tamano: _enumDe(TamanoBoton.values, j['tamano'], TamanoBoton.mediano),
          mostrarExistencias: j['mostrarExistencias'] as bool? ?? false,
          orden: [for (final id in j['orden'] as List<Object?>? ?? const []) id as String],
        );

  final TipoDiseno tipo;
  final TamanoBoton tamano;

  /// En la Lista con buscador, muestra las Existencias de cada Producto.
  final bool mostrarExistencias;

  /// Los Productos en el orden en que el Dueño arrastró los botones.
  final List<String> orden;

  /// Ancho mínimo de un botón, según el tamaño.
  double get anchoBoton => switch (tamano) {
        TamanoBoton.chico => 96,
        TamanoBoton.mediano => 132,
        TamanoBoton.grande => 180,
      };

  /// Los Productos en el orden del Dueño; los que no están en [orden] van al final, en su orden de llegada.
  List<Producto> ordenar(List<Producto> productos) {
    final posicion = {for (var i = 0; i < orden.length; i++) orden[i]: i};
    final indexados = [for (var i = 0; i < productos.length; i++) (i, productos[i])];
    indexados.sort((a, b) {
      final pa = posicion[a.$2.id] ?? orden.length + a.$1;
      final pb = posicion[b.$2.id] ?? orden.length + b.$1;
      return pa.compareTo(pb);
    });
    return [for (final (_, p) in indexados) p];
  }

  /// Los Productos de una Categoría; con null, todos.
  static List<Producto> deCategoria(List<Producto> productos, String? categoriaId) =>
      categoriaId == null ? productos : [for (final p in productos) if (p.categoriaId == categoriaId) p];

  DisenoCaja copiar({TipoDiseno? tipo, TamanoBoton? tamano, bool? mostrarExistencias, List<String>? orden}) => DisenoCaja(
        tipo: tipo ?? this.tipo,
        tamano: tamano ?? this.tamano,
        mostrarExistencias: mostrarExistencias ?? this.mostrarExistencias,
        orden: orden ?? this.orden,
      );

  Map<String, Object?> aJson() => {
        'tipo': _codigo(tipo),
        'tamano': _codigo(tamano),
        'mostrarExistencias': mostrarExistencias,
        'orden': orden,
      };
}
