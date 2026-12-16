import 'api/api_pos.dart';

/// De dónde sale el token push de este dispositivo (Firebase Cloud Messaging en Android e iOS).
///
/// La app arranca con [SinPush]: conectar Firebase pide el proyecto y sus archivos de configuración, que pone una persona.
/// Con eso, una implementación con `firebase_messaging` devuelve `FirebaseMessaging.instance.getToken()`.
abstract interface class FuenteDePush {
  /// El token, o null si este dispositivo no recibe notificaciones (o el usuario no dio permiso).
  Future<String?> token();

  /// "android", "ios", "web"…
  String get plataforma;
}

/// Sin notificaciones push: el Resumen diario se ve igual en la app.
class SinPush implements FuenteDePush {
  const SinPush();

  @override
  Future<String?> token() async => null;

  @override
  String get plataforma => 'ninguna';
}

/// Registra el dispositivo del Dueño para recibir el Resumen diario, el único push del MVP.
Future<void> registrarParaResumenDiario(ApiPos api, FuenteDePush fuente) async {
  final token = await fuente.token();
  if (token == null) return;
  await api.post('/notificaciones/registro', {'token': token, 'plataforma': fuente.plataforma});
}

/// La hora y el interruptor del Resumen diario.
class AjustesResumenDiario {
  const AjustesResumenDiario({required this.encendido, required this.hora});

  factory AjustesResumenDiario.deJson(Map<String, Object?> j) =>
      AjustesResumenDiario(encendido: j['encendido'] as bool, hora: j['hora'] as String);

  final bool encendido;

  /// "21:00", hora de Guatemala.
  final String hora;

  Map<String, Object?> aJson() => {'encendido': encendido, 'hora': hora};
}
