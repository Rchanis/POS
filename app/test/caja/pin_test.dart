import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/pin.dart';

/// Ticket 19: la Caja verifica sin conexión el PIN que el servidor guardó con PBKDF2.
void main() {
  test('PBKDF2-HMAC-SHA256 da el vector de prueba del RFC 7914', () {
    final hash = Pin.pbkdf2(utf8.encode('passwd'), utf8.encode('salt'), 1, 32);
    expect(hash.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc');
  });

  test('acepta un PIN guardado con el formato del servidor (20 000 iteraciones)', () {
    const delServidor = '20000.AAECAwQFBgcICQoLDA0ODw==.jyZbP0DudYp2xv+E2RMPsoZM4RqbccH9HZw/lvr/MDQ=';

    expect(Pin.verificar('4821', delServidor), isTrue);
    expect(Pin.verificar('4822', delServidor), isFalse);
  });

  test('un hash dañado o vacío no deja entrar', () {
    expect(Pin.verificar('4821', null), isFalse);
    expect(Pin.verificar('4821', 'basura'), isFalse);
  });

  test('el PIN es de 4 dígitos', () {
    expect(Pin.esValido('0482'), isTrue);
    expect(Pin.esValido('482'), isFalse);
    expect(Pin.esValido('48a1'), isFalse);
  });
}
