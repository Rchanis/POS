import 'package:flutter/foundation.dart';

import 'api/api_pos.dart';
import 'local/base_local.dart';

/// Estado de la app por encima de las pantallas: la sesión del Usuario y el Negocio.
///
/// La sesión se guarda en la base local para no pedir la contraseña cada vez que se abre la app.
class Aplicacion extends ChangeNotifier {
  Aplicacion({required this.api, required this.base});

  final ApiPos api;
  final BaseLocal base;

  SesionApi? _sesion;
  String? _nombreNegocio;

  SesionApi? get sesion => _sesion;
  String? get nombreNegocio => _nombreNegocio;

  /// Recupera la sesión guardada, si hay.
  Future<void> arrancar() async {
    final guardada = await base.leer('app', 'sesion');
    if (guardada == null) return;
    _sesion = SesionApi.deJson(guardada['sesion'] as Map<String, Object?>);
    _nombreNegocio = guardada['nombreNegocio'] as String?;
    api.usarSesion(_sesion);
    notifyListeners();
  }

  /// Entra con correo y contraseña. Lanza [ErrorApi] con `credenciales_invalidas` o [SinConexion].
  Future<void> iniciarSesion(String correo, String contrasena) async {
    final sesion = await api.iniciarSesion(correo.trim(), contrasena);
    api.usarSesion(sesion);
    final negocio = await api.get('') as Map<String, Object?>;
    _sesion = sesion;
    _nombreNegocio = negocio['nombre'] as String;
    await base.guardar('app', 'sesion', {'sesion': sesion.aJson(), 'nombreNegocio': _nombreNegocio});
    notifyListeners();
  }

  Future<void> cerrarSesion() async {
    _sesion = null;
    _nombreNegocio = null;
    api.usarSesion(null);
    await base.borrarTodo();
    notifyListeners();
  }
}
