import '../api/api_pos.dart';
import '../dominio/medidas.dart';
import 'producto.dart';

/// Lo que el Dueño hace con el catálogo en el servidor. Todo pide conexión: lanza [SinConexion] sin internet.
class CatalogoRemoto {
  const CatalogoRemoto(this.api);

  final ApiPos api;

  Future<List<Producto>> productos() async =>
      [for (final p in await api.get('/productos') as List<Object?>) Producto.deJson(p as Map<String, Object?>)];

  /// Crea (sin [id]) o reemplaza un Producto. [datos] lleva nombre, unidadBase (código), precio, presentaciones…
  Future<Producto> guardar(String? id, Map<String, Object?> datos) async => Producto.deJson(
      (id == null ? await api.post('/productos', datos) : await api.put('/productos/$id', datos)) as Map<String, Object?>);

  /// Las Unidades de medida propias del Negocio.
  Future<List<Unidad>> unidadesPropias() async =>
      [for (final u in await api.get('/unidades') as List<Object?>) Unidad.deJson(u as Map<String, Object?>)];

  Future<Unidad> crearUnidad({required String codigo, required String nombre, required String plural, required int decimales}) async =>
      Unidad.deJson(await api.post('/unidades', {'codigo': codigo, 'nombre': nombre, 'plural': plural, 'decimales': decimales})
          as Map<String, Object?>);
}
