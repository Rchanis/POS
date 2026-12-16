/// No hay internet o el servidor no responde. Lo que pide conexión debe decirlo claro al usuario.
class SinConexion implements Exception {
  const SinConexion();

  @override
  String toString() => 'SinConexion';
}

/// La API respondió con un error. [codigo] es estable y sirve para decidir qué mostrar.
class ErrorApi implements Exception {
  const ErrorApi(this.estado, this.codigo, this.mensaje, {this.datos = const {}});

  final int estado;
  final String codigo;
  final String mensaje;

  /// El cuerpo completo de la respuesta de error (por ejemplo, el Cliente con el mismo teléfono).
  final Map<String, Object?> datos;

  @override
  String toString() => 'ErrorApi($estado, $codigo, $mensaje)';
}

/// Sesión abierta en la API.
class SesionApi {
  const SesionApi({
    required this.token,
    required this.negocioId,
    required this.usuarioId,
    required this.rol,
    required this.nombre,
  });

  factory SesionApi.deJson(Map<String, Object?> j) => SesionApi(
        token: j['token'] as String,
        negocioId: j['negocioId'] as String,
        usuarioId: j['usuarioId'] as String,
        rol: j['rol'] as String,
        nombre: j['nombre'] as String,
      );

  final String token;
  final String negocioId;
  final String usuarioId;
  final String rol;
  final String nombre;

  bool get esDueno => rol == 'Dueno';

  Map<String, Object?> aJson() =>
      {'token': token, 'negocioId': negocioId, 'usuarioId': usuarioId, 'rol': rol, 'nombre': nombre};
}

/// Un dispositivo registrado (Caja o Solo administrar) y su token.
class DispositivoApi {
  const DispositivoApi({
    required this.id,
    required this.negocioId,
    required this.tipo,
    required this.nombre,
    required this.serie,
    required this.token,
  });

  factory DispositivoApi.deJson(Map<String, Object?> j) => DispositivoApi(
        id: j['id'] as String,
        negocioId: j['negocioId'] as String,
        tipo: j['tipo'] as String,
        nombre: j['nombre'] as String,
        serie: j['serie'] as String?,
        token: j['token'] as String,
      );

  final String id;
  final String negocioId;
  final String tipo;
  final String nombre;
  final String? serie;
  final String token;

  bool get esCaja => tipo == 'Caja';

  DispositivoApi conNombre(String nombre) =>
      DispositivoApi(id: id, negocioId: negocioId, tipo: tipo, nombre: nombre, serie: serie, token: token);

  Map<String, Object?> aJson() =>
      {'id': id, 'negocioId': negocioId, 'tipo': tipo, 'nombre': nombre, 'serie': serie, 'token': token};
}

/// La API propia, como la ve la app. La app nunca habla con una base de datos (ADR 0002).
///
/// Toda llamada lanza [SinConexion] si no hay internet y [ErrorApi] si la API la rechaza.
abstract interface class ApiPos {
  /// [instalacion] identifica esta instalación de la app: si un Dueño entra desde una nueva, se le avisa por correo.
  Future<SesionApi> iniciarSesion(String correo, String contrasena, {String? instalacion});

  /// Rutas que no piden sesión (recuperar la contraseña, aceptar una invitación).
  Future<Object?> sinSesion(String ruta, Object? cuerpo);

  /// Usa la sesión de las llamadas siguientes (o ninguna con null).
  void usarSesion(SesionApi? sesion);

  /// Pide una ruta del Negocio de la sesión ("" es el Negocio mismo).
  Future<Object?> get(String ruta);

  Future<Object?> post(String ruta, Object? cuerpo);

  Future<Object?> put(String ruta, Object? cuerpo);

  Future<Object?> delete(String ruta);

  /// Un archivo del Negocio (un reporte en Excel, una exportación): sus bytes tal cual. Con [cuerpo] se pide por POST.
  Future<List<int>> descargar(String ruta, {Object? cuerpo});

  /// Usa el token del dispositivo en las llamadas de la Caja (o ninguno con null).
  void usarDispositivo(DispositivoApi? dispositivo);

  /// Llamadas de la Caja (bajada, subida de la cola), autenticadas con el token del dispositivo.
  Future<Object?> getCaja(String ruta);

  Future<Object?> postCaja(String ruta, Object? cuerpo);

  Future<Object?> putCaja(String ruta, Object? cuerpo);
}
