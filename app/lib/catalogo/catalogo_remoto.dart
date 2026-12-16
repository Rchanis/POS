import '../api/api_pos.dart';
import '../caja/diseno_caja.dart';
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

  Future<List<Producto>> porCompletar() async =>
      [for (final p in await api.get('/productos/por-completar') as List<Object?>) Producto.deJson(p as Map<String, Object?>)];

  /// Las Unidades de medida propias del Negocio.
  Future<List<Unidad>> unidadesPropias() async =>
      [for (final u in await api.get('/unidades') as List<Object?>) Unidad.deJson(u as Map<String, Object?>)];

  Future<Unidad> crearUnidad({required String codigo, required String nombre, required String plural, required int decimales}) async =>
      Unidad.deJson(await api.post('/unidades', {'codigo': codigo, 'nombre': nombre, 'plural': plural, 'decimales': decimales})
          as Map<String, Object?>);

  Future<List<Categoria>> categorias() async =>
      [for (final c in await api.get('/categorias') as List<Object?>) Categoria.deJson(c as Map<String, Object?>)];

  Future<Categoria> crearCategoria(String nombre) async =>
      Categoria.deJson(await api.post('/categorias', {'nombre': nombre}) as Map<String, Object?>);

  /// Las Cajas del Negocio con su Diseño de caja.
  Future<List<CajaConDiseno>> cajas() async => [
        for (final d in (await api.get('/dispositivos') as List<Object?>).cast<Map<String, Object?>>())
          if (d['tipo'] == 'Caja')
            CajaConDiseno(id: d['id'] as String, nombre: d['nombre'] as String, diseno: DisenoCaja.deJson(d['diseno'] as Map<String, Object?>?)),
      ];

  Future<void> guardarDiseno(String cajaId, DisenoCaja diseno) => api.put('/dispositivos/$cajaId/diseno', diseno.aJson());
}

class CajaConDiseno {
  const CajaConDiseno({required this.id, required this.nombre, required this.diseno});

  final String id;
  final String nombre;
  final DisenoCaja diseno;
}
