import 'package:decimal/decimal.dart';

import 'api.dart';
import 'api_ventas.dart';
import 'cola.dart';
import 'encargo.dart';

/// La parte de [ApiDeVentas] de ApiHttp.
mixin ApiDeVentasHttp implements ApiDeVentas {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<(Encargo, Cliente)> entregar(OperacionPendiente venta) async {
    final json = await delNegocio(
      venta.usuario,
      'PUT',
      'ventas/${venta.id}',
      venta.datos,
    ) as Map<String, dynamic>;
    return (
      Encargo.deJson(json['encargo'] as Map<String, dynamic>),
      Cliente.deJson(json['cliente'] as Map<String, dynamic>),
    );
  }

  @override
  Future<Encargo> devolverAnticipo(OperacionPendiente devolucion) async =>
      Encargo.deJson(
        await delNegocio(
          devolucion.usuario,
          'PUT',
          'anticipos-devueltos/${devolucion.id}',
          devolucion.datos,
        ) as Map<String, dynamic>,
      );

  @override
  Future<Cliente> cambiarFiado(
    Usuario usuario,
    String clienteId, {
    required bool puedeFiar,
    Decimal? limite,
  }) async => Cliente.deJson(
    await delNegocio(usuario, 'PUT', 'clientes/$clienteId/fiado', {
      'puedeFiar': puedeFiar,
      'limite': limite?.toString(),
    }) as Map<String, dynamic>,
  );

  @override
  Future<void> cambiarLimiteBloquea(Usuario usuario, bool bloquea) =>
      delNegocio(usuario, 'PUT', 'limite-de-fiado', {'bloquea': bloquea});
}
