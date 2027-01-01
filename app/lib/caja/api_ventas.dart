import 'package:decimal/decimal.dart';

import 'api.dart';
import 'cola.dart';
import 'encargo.dart';

/// Entregas y Fiado de la API. Todo puede lanzar [SinConexion] o [Rechazo].
abstract interface class ApiDeVentas {
  /// Con conexión: se rechaza si algo cambió desde que la Caja hizo la cuenta. Devuelve cómo quedaron los dos.
  Future<(Encargo, Cliente)> entregar(OperacionPendiente venta);

  /// Con conexión: se rechaza si pasa de lo que sobra.
  Future<Encargo> devolverAnticipo(OperacionPendiente devolucion);

  /// Solo el Dueño. Sin [limite], no tiene.
  Future<Cliente> cambiarFiado(
    Usuario usuario,
    String clienteId, {
    required bool puedeFiar,
    Decimal? limite,
  });

  /// Solo el Dueño. En falso, pasar el Límite de Fiado solo avisa.
  Future<void> cambiarLimiteBloquea(Usuario usuario, bool bloquea);
}
