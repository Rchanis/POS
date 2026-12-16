import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 45: un dispositivo dado de baja sube lo pendiente y luego borra sus datos.
void main() {
  test('al reconectarse sube lo pendiente y después borra todo lo de la Caja', () async {
    final api = ApiFalsa()..guardarProducto(productoPorPieza('pan', 'Pan dulce', 1.5));
    final base = BaseLocalEnMemoria();
    final motor = MotorCaja(api: api, base: base, dispositivo: api.dispositivo, usuario: duenoDePrueba);
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    api.conectada = false;
    await motor.agregar((await motor.productos()).single);
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(150))]);
    api
      ..conectada = true
      ..dadoDeBaja = true;

    final resultado = await motor.sincronizar();

    expect(resultado.dadoDeBaja, isTrue);
    expect(api.recibidas.keys, contains(venta.id));
    expect(await motor.productos(), isEmpty);
    expect(await motor.pendientesDeSubir(), 0);
  });
}
