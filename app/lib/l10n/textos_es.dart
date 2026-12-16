// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'textos.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class TextosEs extends Textos {
  TextosEs([String locale = 'es']) : super(locale);

  @override
  String get nombreApp => 'POS';

  @override
  String get entrarTitulo => 'Entrar a tu Negocio';

  @override
  String get correo => 'Correo';

  @override
  String get contrasena => 'Contraseña';

  @override
  String get entrar => 'Entrar';

  @override
  String get salir => 'Salir';

  @override
  String get faltaCorreoOContrasena => 'Escribe tu correo y tu contraseña.';

  @override
  String get credencialesInvalidas =>
      'El correo o la contraseña no son correctos.';

  @override
  String get necesitaInternet =>
      'Esto necesita internet. Revisa tu conexión e intenta de nuevo.';

  @override
  String errorInesperado(String mensaje) {
    return 'Algo salió mal: $mensaje';
  }

  @override
  String hola(String nombre) {
    return 'Hola, $nombre';
  }
}
