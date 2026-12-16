import '../api/api_pos.dart';
import '../catalogo/producto.dart';
import '../local/base_local.dart';
import 'texto.dart';

/// El Usuario que está usando la Caja.
class UsuarioCaja {
  const UsuarioCaja({required this.id, required this.nombre, required this.rol});

  factory UsuarioCaja.deJson(Map<String, Object?> j) =>
      UsuarioCaja(id: j['id'] as String, nombre: j['nombre'] as String, rol: j['rol'] as String);

  final String id;
  final String nombre;
  final String rol;

  bool get esDueno => rol == 'Dueno';

  Map<String, Object?> aJson() => {'id': id, 'nombre': nombre, 'rol': rol};
}

/// La configuración que la Caja bajó del servidor.
class ConfiguracionCaja {
  const ConfiguracionCaja({required this.nombreNegocio, required this.nombreCaja, required this.serie});

  factory ConfiguracionCaja.deJson(Map<String, Object?> j) => ConfiguracionCaja(
        nombreNegocio: j['nombreNegocio'] as String,
        nombreCaja: j['nombreCaja'] as String,
        serie: j['serie'] as String,
      );

  final String nombreNegocio;
  final String nombreCaja;

  /// Serie de Tickets de la Caja ("C1").
  final String serie;

  Map<String, Object?> aJson() => {'nombreNegocio': nombreNegocio, 'nombreCaja': nombreCaja, 'serie': serie};
}

/// Cómo terminó un intento de sincronizar.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({required this.conectado});

  final bool conectado;
}

/// El motor de la Caja: todo lo que pasa en el dispositivo, debajo de la pantalla.
///
/// Funciona igual con y sin conexión para lo permitido sin internet. La base local es la copia del catálogo y la
/// configuración, y la cola de lo hecho en la Caja.
class MotorCaja {
  MotorCaja({required this.api, required this.base, required this.dispositivo, required this.usuario});

  final ApiPos api;
  final BaseLocal base;
  final DispositivoApi dispositivo;

  /// Quién está usando la Caja ahora.
  UsuarioCaja usuario;

  static const _productos = 'productos';
  static const _caja = 'caja';

  /// Baja los cambios del servidor. Sin conexión no falla: devuelve `conectado: false`.
  Future<ResultadoSincronizacion> sincronizar() async {
    try {
      await _bajar();
      return const ResultadoSincronizacion(conectado: true);
    } on SinConexion {
      return const ResultadoSincronizacion(conectado: false);
    }
  }

  Future<void> _bajar() async {
    final marca = (await base.leer(_caja, 'marca'))?['marca'] as int? ?? 0;
    final bajada = await api.getCaja('/bajada?marca=$marca') as Map<String, Object?>;
    final negocio = bajada['negocio'] as Map<String, Object?>;
    final disp = bajada['dispositivo'] as Map<String, Object?>;
    await base.escribir([
      for (final p in (bajada['productos'] as List<Object?>).cast<Map<String, Object?>>())
        Guardar(_productos, p['id'] as String, p),
      Guardar(_caja, 'configuracion', ConfiguracionCaja(
        nombreNegocio: negocio['nombre'] as String,
        nombreCaja: disp['nombre'] as String,
        serie: disp['serie'] as String? ?? '',
      ).aJson()),
      Guardar(_caja, 'marca', {'marca': bajada['marca']}),
    ]);
  }

  Future<ConfiguracionCaja?> configuracion() async {
    final json = await base.leer(_caja, 'configuracion');
    return json == null ? null : ConfiguracionCaja.deJson(json);
  }

  /// Los Productos que la Caja tiene guardados, en el orden en que se crearon.
  Future<List<Producto>> productos() async => [for (final p in await base.todos(_productos)) Producto.deJson(p)];

  /// Busca por nombre, sin importar mayúsculas ni tildes.
  Future<List<Producto>> buscar(String texto) async {
    final buscado = normalizar(texto.trim());
    return [for (final p in await productos()) if (normalizar(p.nombre).contains(buscado)) p];
  }
}
