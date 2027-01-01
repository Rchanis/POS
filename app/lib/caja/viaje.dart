import 'package:decimal/decimal.dart';

import 'api.dart';
import 'caja.dart';

/// A dónde va una cosa comprada cuando llega el Viaje. Lo que [yaEstaba] en la tienda no se suma otra vez.
enum Destino { apartado, existencias, yaEstaba }

class CosaPorLlegar {
  const CosaPorLlegar({
    required this.nombre,
    required this.cantidad,
    required this.destino,
    this.encargoId,
    this.productoId,
    this.costo,
  });

  factory CosaPorLlegar.deJson(Map<String, dynamic> json) => CosaPorLlegar(
    nombre: json['nombre'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    destino: Destino.values.byName(json['destino'] as String),
    encargoId: json['encargoId'] as String?,
    productoId: json['productoId'] as String?,
    costo: switch (json['costo']) {
      final String costo => Decimal.parse(costo),
      _ => null,
    },
  );

  final String nombre;
  final Decimal cantidad;
  final Destino destino;
  final String? encargoId;

  /// Nulo: algo descrito con palabras en un Encargo.
  final String? productoId;

  /// De cada uno, si se sabe.
  final Decimal? costo;

  /// No estaba en el catálogo y entra a Existencias: queda un Producto por completar.
  bool get quedaPorCompletar =>
      destino == Destino.existencias && productoId == null;
}

/// Lo comprado en el Viaje abierto, como lo tiene el servidor.
class ViajePorLlegar {
  const ViajePorLlegar({
    required this.viajeId,
    required this.visto,
    required this.cosas,
  });

  factory ViajePorLlegar.deJson(Map<String, dynamic> json) => ViajePorLlegar(
    viajeId: json['viajeId'] as String?,
    visto: json['visto'] as String,
    cosas: [
      for (final c in json['cosas'] as List)
        CosaPorLlegar.deJson(c as Map<String, dynamic>),
    ],
  );

  /// Nulo si nunca se ha comprado nada.
  final String? viajeId;

  /// Dice exactamente qué se vio. Se devuelve al confirmar, para no cerrar otra cosa sin saberlo.
  final String visto;
  final List<CosaPorLlegar> cosas;

  int get sinPrecio => cosas.where((c) => c.costo == null).length;
}

/// La parte de la API que cierra el Viaje. Solo el Dueño, y pide conexión.
abstract interface class ApiDeViaje {
  Future<ViajePorLlegar> porLlegar(Usuario usuario);

  /// Cierra el Viaje y abre el siguiente. Repetirlo con lo mismo que se vio no cambia nada.
  Future<void> llego(Usuario usuario, ViajePorLlegar viaje, DateTime fecha);
}

/// La parte de [ApiDeViaje] de ApiHttp.
mixin ApiDeViajeHttp implements ApiDeViaje {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<ViajePorLlegar> porLlegar(Usuario usuario) async =>
      ViajePorLlegar.deJson(
        await delNegocio(usuario, 'GET', 'viaje/por-llegar')
            as Map<String, dynamic>,
      );

  @override
  Future<void> llego(Usuario usuario, ViajePorLlegar viaje, DateTime fecha) =>
      delNegocio(usuario, 'PUT', 'viajes/${viaje.viajeId}/llego', {
        'visto': viaje.visto,
        'fecha': fecha.toIso8601String().substring(0, 10),
      });
}

/// La parte de la [Caja] que recibe el Viaje. Nada de esto funciona sin conexión.
class ViajeDeCaja {
  ViajeDeCaja(this._caja, this._api);

  final Caja _caja;
  final Api _api;

  /// Lo que va a llegar, con todo lo que se marcó en este dispositivo ya en el servidor. También baja lo demás:
  /// quizá se compró en otro algo de un Encargo que aquí no se conoce.
  Future<ViajePorLlegar> porLlegar() async {
    final usuario = _caja.usuario!;
    await _caja.compras.alTerminarLoEnCamino;
    await _caja.sincronizar();
    await _subirLoMarcado();
    return _api.porLlegar(usuario);
  }

  /// Recibe exactamente lo que se vio en [viaje]. Si ya cambió, lanza [Rechazo] y no cierra nada.
  /// Si se pierde la respuesta, repetirlo con el mismo [viaje] no hace nada dos veces.
  Future<void> llego(ViajePorLlegar viaje) async {
    final usuario = _caja.usuario!;
    await _subirLoMarcado();
    await _api.llego(usuario, viaje, DateTime.now());
    if (_caja.usuario == usuario) await _caja.sincronizar();
  }

  Future<void> _subirLoMarcado() async {
    await _caja.compras.alTerminarLoEnCamino;
    if (_caja.compras.hayPorSubir) await _caja.sincronizar();
    if (!_caja.compras.hayPorSubir) return;
    if (_caja.sinConexion) throw const SinConexion();
    throw const Rechazo('compras_sin_subir');
  }
}
