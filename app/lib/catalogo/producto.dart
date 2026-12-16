import '../dominio/dinero.dart';
import '../dominio/medidas.dart';

/// Un Producto como lo manda la API y como se guarda en la base local de la Caja.
class Producto {
  const Producto({required this.id, required this.nombre, required this.unidadBase, this.precio});

  factory Producto.deJson(Map<String, Object?> j) => Producto(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        unidadBase: Unidad.deJson(j['unidadBase'] as Map<String, Object?>),
        precio: j['precio'] == null ? null : Dinero.deQuetzales(j['precio'] as num),
      );

  final String id;
  final String nombre;
  final Unidad unidadBase;

  /// Precio por Unidad base, con IVA incluido.
  final Dinero? precio;

  Map<String, Object?> aJson() => {
        'id': id,
        'nombre': nombre,
        'unidadBase': unidadBase.aJson(),
        'precio': precio?.quetzales,
      };
}
