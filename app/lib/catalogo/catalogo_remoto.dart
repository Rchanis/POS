import '../api/api_pos.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import 'producto.dart';

/// Lo que el Dueño hace con el catálogo en el servidor. Todo pide conexión: lanza [SinConexion] sin internet.
class CatalogoRemoto {
  const CatalogoRemoto(this.api);

  final ApiPos api;

  Future<List<Producto>> productos() async =>
      [for (final p in await api.get('/productos') as List<Object?>) Producto.deJson(p as Map<String, Object?>)];

  Future<Producto> crear({required String nombre, required Unidad unidadBase, required Dinero precio}) async =>
      Producto.deJson(await api.post('/productos', {
        'nombre': nombre,
        'unidadBase': unidadBase.codigo,
        'precio': precio.quetzales,
      }) as Map<String, Object?>);

  Future<Producto> editar(String id, {required String nombre, required Dinero precio}) async =>
      Producto.deJson(await api.put('/productos/$id', {'nombre': nombre, 'precio': precio.quetzales}) as Map<String, Object?>);
}
