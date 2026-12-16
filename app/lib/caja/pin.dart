import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// El PIN se guarda y viaja como "iteraciones.sal.hash" (PBKDF2-HMAC-SHA256, en base64), igual que en el servidor.
abstract final class Pin {
  static final _cuatroDigitos = RegExp(r'^\d{4}$');

  static bool esValido(String pin) => _cuatroDigitos.hasMatch(pin);

  /// Verifica un PIN contra el hash que bajó del servidor, sin conexión.
  static bool verificar(String pin, String? guardado) {
    final partes = guardado?.split('.') ?? const [];
    if (partes.length != 3) return false;
    final iteraciones = int.tryParse(partes[0]);
    if (iteraciones == null) return false;
    final esperado = base64.decode(partes[2]);
    final hash = pbkdf2(utf8.encode(pin), base64.decode(partes[1]), iteraciones, esperado.length);
    var diferencia = 0;
    for (var i = 0; i < esperado.length; i++) {
      diferencia |= hash[i] ^ esperado[i];
    }
    return diferencia == 0;
  }

  /// Para pruebas y para el servidor falso: genera un hash con el mismo formato.
  static String hash(String pin, {int iteraciones = 1000}) {
    final aleatorio = Random.secure();
    final sal = Uint8List.fromList([for (var i = 0; i < 16; i++) aleatorio.nextInt(256)]);
    return '$iteraciones.${base64.encode(sal)}.${base64.encode(pbkdf2(utf8.encode(pin), sal, iteraciones, 32))}';
  }

  /// PBKDF2 con HMAC-SHA256 (RFC 8018).
  static Uint8List pbkdf2(List<int> secreto, List<int> sal, int iteraciones, int largo) {
    final hmac = Hmac(sha256, secreto);
    final resultado = BytesBuilder();
    for (var bloque = 1; resultado.length < largo; bloque++) {
      var u = hmac.convert([...sal, bloque >> 24 & 0xff, bloque >> 16 & 0xff, bloque >> 8 & 0xff, bloque & 0xff]).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < iteraciones; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      resultado.add(t);
    }
    return Uint8List.sublistView(resultado.takeBytes(), 0, largo);
  }
}
