import 'package:material_ui/material_ui.dart';

/// Barra oscura de arriba y de abajo.
const colorBarra = Color(0xff1d2433);

/// Franja de aviso, como la de sin conexión.
const fondoAviso = Color(0xfffff3dc);
const textoAviso = Color(0xff8a4e00);

/// Franja y etiqueta de algo bueno, como lo que ya llegó.
const fondoBien = Color(0xffe7f6ec);

/// Franja y etiqueta de algo que falló.
const fondoError = Color(0xfffdecea);

const _texto = Color(0xff1d2433);
const _apagado = Color(0xff5e6878);
const _linea = Color(0xffd9dee6);
const _verde = Color(0xff1f7a4d);

/// Ancho desde el que hay menú arriba y panel al lado.
const anchoComputadora = 820.0;

bool esComputadora(BuildContext context) =>
    MediaQuery.sizeOf(context).width > anchoComputadora;

/// Colores de la demo. Las pantallas los toman del tema:
/// primary azul, tertiary verde (Cobrar, encendido), error rojo, onSurfaceVariant gris.
final tema = ThemeData(
  visualDensity:
      VisualDensity.standard, // igual de fácil de tocar en computadora
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xff0b6bcb),
    primary: const Color(0xff0b6bcb),
    tertiary: _verde,
    error: const Color(0xffb42318),
    surface: Colors.white,
    surfaceContainerLow: const Color(0xfffafbfc),
    onSurface: _texto,
    onSurfaceVariant: _apagado,
    outlineVariant: _linea,
  ),
  dividerTheme: const DividerThemeData(color: _linea, space: 1, thickness: 1),
  inputDecorationTheme: const InputDecorationThemeData(
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
    ),
    floatingLabelBehavior: FloatingLabelBehavior.always,
    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    errorMaxLines: 2,
    helperMaxLines: 2,
  ),
  textTheme: const TextTheme(
    headlineSmall: TextStyle(
      fontSize: 24,
      letterSpacing: 0,
      fontWeight: FontWeight.w700,
    ),
    titleMedium: TextStyle(
      fontSize: 19,
      letterSpacing: 0,
      fontWeight: FontWeight.w700,
    ),
    titleSmall: TextStyle(
      fontSize: 16,
      letterSpacing: 0,
      fontWeight: FontWeight.w700,
    ),
    bodyLarge: TextStyle(fontSize: 16, letterSpacing: 0),
    bodyMedium: TextStyle(fontSize: 14, letterSpacing: 0, color: _apagado),
  ),
);
