/// No hay internet o el servidor no responde. Lo que pide conexión debe decirlo claro al usuario.
class SinConexion implements Exception {
  const SinConexion();

  @override
  String toString() => 'SinConexion';
}

/// La API respondió con un error. [codigo] es estable y sirve para decidir qué mostrar.
class ErrorApi implements Exception {
  const ErrorApi(this.estado, this.codigo, this.mensaje);

  final int estado;
  final String codigo;
  final String mensaje;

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

/// La API propia, como la ve la app. La app nunca habla con una base de datos (ADR 0002).
///
/// Toda llamada lanza [SinConexion] si no hay internet y [ErrorApi] si la API la rechaza.
abstract interface class ApiPos {
  Future<SesionApi> iniciarSesion(String correo, String contrasena);

  /// Usa la sesión de las llamadas siguientes (o ninguna con null).
  void usarSesion(SesionApi? sesion);

  /// Pide una ruta del Negocio de la sesión ("" es el Negocio mismo).
  Future<Object?> get(String ruta);

  Future<Object?> post(String ruta, Object? cuerpo);

  Future<Object?> put(String ruta, Object? cuerpo);
}
