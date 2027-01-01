import 'package:pos/caja/api.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/dinero_del_viaje.dart';

/// El dinero del Viaje de ApiFalsa. Las reglas finas se prueban en el servidor.
mixin ApiDeDineroFalsa implements ApiDeDinero {
  bool get conectada;
  bool get pierdeRespuestas;
  Set<Funcion> get encendidas;
  Map<String, Map<String, dynamic>> get turnos;
  String? get viajeId;
  set viajeId(String? id);

  /// Por Viaje, abierto o cerrado.
  final dinero = <String, DineroDelViaje>{};
  final _quitados = <String>{};

  /// Los cerrados, del más viejo al más nuevo.
  final _cerrados = <(String, DateTime, List<CosaRecibida>)>[];

  void recordarViaje(String id, DateTime llegoEl, List<CosaRecibida> cosas) =>
      _cerrados.add((id, llegoEl, cosas));

  DineroDelViaje dineroDe(String? viajeId) =>
      dinero[viajeId] ?? const DineroDelViaje();

  /// Como el servidor: nulo si se aceptó.
  String? guardarDinero(OperacionPendiente op) {
    if (!op.usuario.esDueno) return 'solo_dueno';
    final esSalida = op.tipo == 'salida_de_efectivo';
    if (esSalida && !turnos.containsKey(op.datos['turnoId'])) {
      return 'turno_desconocido';
    }
    final suyo =
        op.datos['viajeId'] as String? ??
        _cerrados.firstOrNull?.$1 ??
        (viajeId ??= 'v1');
    if (suyo != viajeId && !_cerrados.any((v) => v.$1 == suyo)) {
      return 'viaje_desconocido';
    }
    if (_quitados.contains(op.id)) return null;
    final json = {...op.datos, 'id': op.id};
    dinero[suyo] = esSalida
        ? dineroDe(suyo).conSalida(Salida.deJson(json))
        : dineroDe(suyo).conGasto(Gasto.deJson(json));
    return null;
  }

  @override
  Future<void> anotarGasto(OperacionPendiente gasto) async {
    _revisarDinero(gasto.usuario);
    if (guardarDinero(gasto) case final codigo?) throw Rechazo(codigo);
    if (pierdeRespuestas) throw const SinConexion();
  }

  @override
  Future<void> quitarGasto(Usuario usuario, String id) async {
    _revisarDinero(usuario);
    _quitados.add(id);
    dinero.updateAll((_, d) => d.sinGasto(id));
  }

  @override
  Future<List<ViajeAnterior>> viajesAnteriores(Usuario usuario) async {
    _revisarDinero(usuario);
    return [
      for (final (id, llegoEl, cosas) in _cerrados.reversed)
        ViajeAnterior(
          id: id,
          llegoEl: llegoEl,
          cosas: cosas,
          dinero: dineroDe(id),
        ),
    ];
  }

  void _revisarDinero(Usuario usuario) {
    if (!conectada) throw const SinConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    if (!encendidas.contains(Funcion.compras)) {
      throw const Rechazo('funcion_apagada');
    }
  }
}
