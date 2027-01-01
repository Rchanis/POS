import 'package:decimal/decimal.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/cancelacion.dart';
import 'package:pos/caja/cancelaciones.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/venta.dart';

/// La parte de ApiFalsa que cancela, con las reglas del servidor.
mixin ApiDeCancelacionesFalsa implements ApiDeCancelaciones {
  bool get conectada;
  bool get pierdeRespuestas;
  abstract List<Encargo> anotados;
  abstract List<Cliente> registrados;
  Map<String, Map<String, dynamic>> get turnos;

  /// El pedido se pierde antes de llegar, aunque lo demás conteste.
  bool pierdeCancelaciones = false;

  @override
  Future<(Encargo, Cliente)> cancelar(OperacionPendiente cancelacion) async {
    if (!conectada || pierdeCancelaciones) throw const SinConexion();
    if (aplicarCancelacion(cancelacion) case final codigo?) {
      throw Rechazo(codigo);
    }
    if (pierdeRespuestas) throw const SinConexion();
    final encargo = anotados.firstWhere(
      (e) => e.id == cancelacion.datos['encargoId'],
    );
    return (
      encargo.para(cancelacion.usuario),
      registrados.firstWhere((c) => c.id == encargo.clienteId),
    );
  }

  String? aplicarCancelacion(OperacionPendiente op) {
    final datos = op.datos;
    if (anotados.any((e) => e.cancelacion?.id == op.id)) return null;
    final encargo = anotados
        .where((e) => e.id == datos['encargoId'])
        .firstOrNull;
    if (encargo == null) return 'encargo_desconocido';
    final abiertas = {
      for (final l in encargo.lineas)
        if (l.estado.abierta) l.id,
    };
    if (abiertas.isEmpty) return 'encargo_cerrado';
    if (encargo.dejado != Decimal.zero && !op.usuario.esDueno) {
      return 'cancelar_pide_dueno';
    }
    final vistas = (datos['lineas'] as List).cast<String>();
    if (!abiertas.containsAll(vistas) ||
        abiertas.length != vistas.length ||
        Decimal.parse(datos['monto'] as String) !=
            (encargo.dejado < Decimal.zero ? Decimal.zero : encargo.dejado)) {
      return 'encargo_cambio';
    }
    final devueltos = [
      for (final d in datos['devueltos'] as List)
        AnticipoDevuelto.deJson({
          ...d as Map<String, dynamic>,
          'usuario': op.usuario.nombre,
          'devueltoEn': datos['canceladoEn'],
        }),
    ];
    if (devueltos.any((d) => d.metodo != MetodoDePago.saldoAFavor) &&
        turnos[datos['turnoId']]?['contado'] != null) {
      return 'turno_cerrado';
    }
    final nuevo = encargo.conCancelacion(
      Cancelacion.deJson({...datos, 'id': op.id, 'usuario': op.usuario.nombre}),
      devueltos,
    );
    anotados = [for (final e in anotados) e.id == nuevo.id ? nuevo : e];
    for (final d in devueltos) {
      if (d.metodo == MetodoDePago.saldoAFavor) {
        _mover(encargo.clienteId, -d.monto);
      }
    }
    return null;
  }

  /// Falso: no le alcanza.
  bool usarSaldo(String clienteId, Decimal monto) {
    if (monto > registrados.firstWhere((c) => c.id == clienteId).aFavor) {
      return false;
    }
    _mover(clienteId, monto);
    return true;
  }

  void _mover(String clienteId, Decimal monto) => registrados = [
    for (final c in registrados)
      c.id == clienteId ? c.conSaldo(c.saldo + monto) : c,
  ];
}
