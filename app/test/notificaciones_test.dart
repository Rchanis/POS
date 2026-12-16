import 'package:flutter_test/flutter_test.dart';
import 'package:pos/notificaciones.dart';

import 'caja/apoyo/api_falsa.dart';

class _PushDePrueba implements FuenteDePush {
  _PushDePrueba(this._token);

  final String? _token;

  @override
  Future<String?> token() async => _token;

  @override
  String get plataforma => 'android';
}

/// Ticket 44: el dispositivo del Dueño se registra para el Resumen diario solo si tiene token push.
void main() {
  test('con token se registra el dispositivo; sin token no se pide nada', () async {
    final api = ApiFalsa();

    await registrarParaResumenDiario(api, _PushDePrueba('token-1'));
    await registrarParaResumenDiario(api, const SinPush());

    expect(api.registrosPush, [
      {'token': 'token-1', 'plataforma': 'android'},
    ]);
  });
}
