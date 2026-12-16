import 'package:flutter_test/flutter_test.dart';
import 'package:pos/aplicacion.dart';

/// Ticket 22: el Dueño pega el enlace del correo o de la invitación tal como le llegó.
void main() {
  test('saca el token de un enlace de la app', () {
    expect(tokenDeEnlace('pos://app/restablecer?token=abc.def.g%2Bh'), 'abc.def.g+h');
  });

  test('acepta el token solo', () {
    expect(tokenDeEnlace('  abc.def.ghi '), 'abc.def.ghi');
  });
}
