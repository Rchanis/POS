import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'api/api_pos.dart';
import 'caja/fotos.dart';
import 'caja/motor_caja.dart';
import 'guia/guia_de_inicio.dart';
import 'local/base_local.dart';
import 'notificaciones.dart';

/// Estado de la app por encima de las pantallas: la sesión, el dispositivo registrado y el motor de la Caja.
///
/// La sesión y el dispositivo se guardan en la base local para no pedirlos cada vez que se abre la app.
class Aplicacion extends ChangeNotifier {
  Aplicacion({required this.api, required this.base, this.fotos, this.push = const SinPush()});

  /// De dónde sale el token para el Resumen diario.
  final FuenteDePush push;

  final ApiPos api;
  final BaseLocal base;

  /// Dónde se guardan las fotos de Comprobante hasta que suben.
  final AlmacenFotos? fotos;

  SesionApi? _sesion;
  String? _nombreNegocio;
  DispositivoApi? _dispositivo;
  MotorCaja? _motor;
  Timer? _reloj;
  EstadoGuia? _guia;
  EstadoDePago _estadoDePago = EstadoDePago.normal;
  int? _diasParaSoloConsulta;

  /// Cada cuánto la Caja intenta sincronizar sola, para subir lo pendiente cuando vuelve la conexión.
  static const cadaCuantoSincronizar = Duration(minutes: 1);

  SesionApi? get sesion => _sesion;
  String? get nombreNegocio => _nombreNegocio;
  DispositivoApi? get dispositivo => _dispositivo;

  /// Dónde va la Guía de inicio del Dueño; null si no se pudo saber (sin conexión) o no es Dueño.
  EstadoGuia? get guia => _guia;

  /// El Dueño sigue la Guía de inicio antes que nada.
  bool get enGuia => _sesion != null && (_guia?.terminada == false);

  /// En qué etapa está el pago del Negocio y, en gracia, cuántos días faltan para Solo consulta.
  /// Con sesión lo dice el servidor; en una Caja sin sesión, lo último que bajó la Caja.
  Future<(EstadoDePago, int?)> estadoDePago() async {
    if (_sesion != null) return (_estadoDePago, _diasParaSoloConsulta);
    final config = await _motor?.configuracion();
    return (config?.estadoDePago ?? EstadoDePago.normal, config?.diasParaSoloConsulta);
  }

  void _leerNegocio(Map<String, Object?> negocio) {
    _nombreNegocio = negocio['nombre'] as String;
    _estadoDePago = EstadoDePago.deCodigo(negocio['estadoDePago'] as String?);
    _diasParaSoloConsulta = negocio['diasParaSoloConsulta'] as int?;
  }

  /// El motor de la Caja, si este dispositivo es Caja y hay un Usuario.
  MotorCaja? get motor => _motor;

  /// Recupera la sesión y el dispositivo guardados, si hay.
  Future<void> arrancar() async {
    final guardada = await base.leer('app', 'sesion');
    if (guardada != null) {
      _sesion = SesionApi.deJson(guardada['sesion'] as Map<String, Object?>);
      _nombreNegocio = guardada['nombreNegocio'] as String?;
      api.usarSesion(_sesion);
    }
    final dispositivo = await base.leer('app', 'dispositivo');
    if (dispositivo != null) _usarDispositivo(DispositivoApi.deJson(dispositivo));
    _armarMotor();
    notifyListeners();
    await recargarGuia();
    // El token push puede cambiar: se vuelve a registrar cada vez que abre la app un Dueño.
    if (_sesion?.esDueno ?? false) unawaited(registrarParaResumenDiario(api, push).catchError((_) {}));
  }

  /// Pregunta a la API dónde va la Guía de inicio. Sin conexión se queda con lo último que supo.
  Future<void> recargarGuia() async {
    final sesion = _sesion;
    if (sesion == null || !sesion.esDueno) {
      _guia = null;
      return;
    }
    try {
      _guia = await GuiaRemota(api).estado();
      notifyListeners();
    } on Exception {
      // Sin conexión (o una API vieja) no frena la app: la Caja igual se bloquea con lo que bajó.
      return;
    }
  }

  /// Entra con correo y contraseña. Lanza [ErrorApi] con `credenciales_invalidas` o [SinConexion].
  Future<void> iniciarSesion(String correo, String contrasena) async =>
      _usarSesion(await api.iniciarSesion(correo.trim(), contrasena, instalacion: await _instalacion()));

  /// Acepta la invitación de otro Dueño con su propia cuenta y entra. Pide conexión.
  Future<void> aceptarInvitacion({required String enlace, required String nombre, required String correo, required String contrasena}) async {
    final json = await api.sinSesion('/invitaciones/aceptar',
        {'token': tokenDeEnlace(enlace), 'nombre': nombre.trim(), 'correo': correo.trim(), 'contrasena': contrasena});
    await _usarSesion(SesionApi.deJson(json as Map<String, Object?>));
  }

  /// Pide el enlace para recuperar la contraseña. La API responde igual exista o no el correo.
  Future<void> recuperarContrasena(String correo) => api.sinSesion('/sesiones/recuperar', {'correo': correo.trim()});

  Future<void> restablecerContrasena(String enlace, String contrasena) =>
      api.sinSesion('/sesiones/restablecer', {'token': tokenDeEnlace(enlace), 'contrasena': contrasena});

  /// Un id al azar de esta instalación, guardado para siempre en la base local.
  Future<String> _instalacion() async {
    final guardada = (await base.leer('app', 'instalacion'))?['id'] as String?;
    if (guardada != null) return guardada;
    final nueva = const Uuid().v4();
    await base.guardar('app', 'instalacion', {'id': nueva});
    return nueva;
  }

  Future<void> _usarSesion(SesionApi sesion) async {
    api.usarSesion(sesion);
    final negocio = await api.get('') as Map<String, Object?>;
    _sesion = sesion;
    _leerNegocio(negocio);
    await base.guardar('app', 'sesion', {'sesion': sesion.aJson(), 'nombreNegocio': _nombreNegocio});
    _armarMotor();
    await recargarGuia();
    notifyListeners();
    if (sesion.esDueno) unawaited(registrarParaResumenDiario(api, push).catchError((_) {}));
  }

  /// Vuelve a leer el nombre del Negocio, por ejemplo después de cambiarlo en la Guía de inicio.
  Future<void> recargarNegocio() async {
    final negocio = await api.get('') as Map<String, Object?>;
    _leerNegocio(negocio);
    await base.guardar('app', 'sesion', {'sesion': _sesion!.aJson(), 'nombreNegocio': _nombreNegocio});
    notifyListeners();
  }

  /// Cierra la sesión del Usuario. El registro del dispositivo y lo pendiente de subir se quedan.
  Future<void> cerrarSesion() async {
    _sesion = null;
    _nombreNegocio = null;
    _guia = null;
    _motor = null;
    _reloj?.cancel();
    api.usarSesion(null);
    await base.borrar('app', 'sesion');
    notifyListeners();
  }

  /// Registra este dispositivo como "Caja" o "SoloAdministrar". Pide conexión.
  Future<void> registrarDispositivo(String tipo) async =>
      _usarNuevoDispositivo(await api.post('/dispositivos', {'tipo': tipo}) as Map<String, Object?>);

  /// Este dispositivo pasa a ser la Caja que reemplaza a otra (perdida o dañada): hereda su nombre y Diseño de caja,
  /// con una serie nueva. Pide conexión.
  Future<void> reemplazarCaja(String cajaId) async =>
      _usarNuevoDispositivo(await api.post('/dispositivos/$cajaId/reemplazar', const <String, Object?>{}) as Map<String, Object?>);

  Future<void> _usarNuevoDispositivo(Map<String, Object?> json) async {
    final dispositivo = DispositivoApi.deJson({...json, 'negocioId': _sesion!.negocioId});
    await base.guardar('app', 'dispositivo', dispositivo.aJson());
    _usarDispositivo(dispositivo);
    _armarMotor();
    await _motor?.sincronizar();
    notifyListeners();
  }

  /// Cambia el nombre de esta Caja. Pide conexión.
  Future<void> renombrarCaja(String nombre) async {
    final dispositivo = _dispositivo!;
    await api.put('/dispositivos/${dispositivo.id}', {'nombre': nombre});
    final renombrado = dispositivo.conNombre(nombre);
    await base.guardar('app', 'dispositivo', renombrado.aJson());
    _usarDispositivo(renombrado);
    await _motor?.sincronizar();
    notifyListeners();
  }

  void _usarDispositivo(DispositivoApi dispositivo) {
    _dispositivo = dispositivo;
    api.usarDispositivo(dispositivo);
  }

  void _armarMotor() {
    final dispositivo = _dispositivo;
    final sesion = _sesion;
    if (dispositivo == null || !dispositivo.esCaja || sesion == null) return;
    final motor = _motor = MotorCaja(
      api: api,
      base: base,
      dispositivo: dispositivo,
      usuario: UsuarioCaja(id: sesion.usuarioId, nombre: sesion.nombre, rol: sesion.rol),
      fotos: fotos,
    )..alDarseDeBaja = _olvidarDispositivo;
    _reloj?.cancel();
    _reloj = Timer.periodic(cadaCuantoSincronizar, (_) => motor.sincronizar());
    // Si ya hay Usuarios con PIN, la Caja arranca esperando PIN: abrir la app no deja entrar como el Dueño.
    motor.usuariosDeLaCaja().then((usuarios) {
      if (usuarios.isNotEmpty && identical(_motor, motor)) {
        motor.cambiarUsuario();
        notifyListeners();
      }
    });
  }

  /// El Dueño dio de baja este dispositivo: el motor ya subió lo pendiente y borró la base; se olvida todo.
  void _olvidarDispositivo() {
    _reloj?.cancel();
    _motor = null;
    _dispositivo = null;
    _sesion = null;
    _nombreNegocio = null;
    _guia = null;
    api.usarDispositivo(null);
    api.usarSesion(null);
    notifyListeners();
  }

  /// Avisa a las pantallas que cambió quién usa la Caja.
  void cambioDeUsuario() => notifyListeners();

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }
}

/// El token de un enlace ("pos://app/restablecer?token=…"), o el texto tal cual si ya es el token.
String tokenDeEnlace(String enlace) {
  final texto = enlace.trim();
  final uri = Uri.tryParse(texto);
  return uri?.queryParameters['token'] ?? texto;
}
