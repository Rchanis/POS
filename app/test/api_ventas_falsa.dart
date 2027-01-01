import 'package:decimal/decimal.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_ventas.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/venta.dart';

/// La parte de ApiFalsa que entrega, devuelve y fía, con las reglas del servidor.
mixin ApiDeVentasFalsa implements ApiDeVentas {
  bool get conectada;
  bool get pierdeRespuestas;
  abstract List<Encargo> anotados;
  abstract List<Cliente> registrados;
  Map<String, Map<String, dynamic>> get turnos;

  bool limiteBloquea = false;

  /// Lo que se espera antes de contestar la ruta de entregar.
  Future<void>? demoraDeVenta;

  /// Otro dispositivo cambió el precio.
  void cambiarElPrecio(String encargoId, String lineaId, Decimal precio) {
    final json = _encargo(encargoId)!.aJson();
    for (final l in json['lineas'] as List<Map<String, dynamic>>) {
      if (l['id'] == lineaId) l['precio'] = '$precio';
    }
    _cambiar(Encargo.deJson(json));
  }

  void ponerFiado(String clienteId, bool puedeFiar, Decimal? limite) {
    registrados = [
      for (final c in registrados)
        c.id == clienteId
            ? Cliente.deJson({
                ...c.aJson(),
                'puedeFiar': puedeFiar,
                'limite': limite?.toString(),
                'saldoEn': '2027-01-09T16:00:00Z',
              })
            : c,
    ];
  }

  @override
  Future<(Encargo, Cliente)> entregar(OperacionPendiente venta) async {
    _siHayConexion();
    await demoraDeVenta;
    if (aplicarVenta(venta, yaPaso: false) case final codigo?) {
      throw Rechazo(codigo);
    }
    if (pierdeRespuestas) throw const SinConexion();
    final encargo = _encargo(venta.datos['encargoId'])!;
    return (
      encargo.para(venta.usuario),
      registrados.firstWhere((c) => c.id == encargo.clienteId),
    );
  }

  @override
  Future<Encargo> devolverAnticipo(OperacionPendiente devolucion) async {
    _siHayConexion();
    final encargo = _encargo(devolucion.datos['encargoId'])!;
    if (AnticipoDevuelto.deLaCola(devolucion)!.monto > encargo.sobra) {
      throw const Rechazo('devolucion_de_mas');
    }
    aplicarDevolucion(devolucion);
    if (pierdeRespuestas) throw const SinConexion();
    return _encargo(encargo.id)!.para(devolucion.usuario);
  }

  @override
  Future<Cliente> cambiarFiado(
    Usuario usuario,
    String clienteId, {
    required bool puedeFiar,
    Decimal? limite,
  }) async {
    _siHayConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    ponerFiado(clienteId, puedeFiar, limite);
    return registrados.firstWhere((c) => c.id == clienteId);
  }

  @override
  Future<void> cambiarLimiteBloquea(Usuario usuario, bool bloquea) async {
    _siHayConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    limiteBloquea = bloquea;
  }

  String? aplicarVenta(OperacionPendiente op, {bool yaPaso = true}) {
    final dicha = Venta.deJson(Venta.deLaCola(op).aJson());
    if (anotados.any((e) => e.ventas.any((v) => v.id == op.id))) return null;
    if (!turnos.containsKey(op.datos['turnoId'])) return 'turno_desconocido';
    final encargo = _encargo(op.datos['encargoId']);
    if (encargo == null) return 'encargo_desconocido';
    if (anotados.any(
      (e) =>
          e.anticipos.any((a) => a.numero == dicha.numero) ||
          e.ventas.any((v) => v.numero == dicha.numero),
    )) {
      return 'numero_repetido';
    }
    LineaDeEncargo suya(LineaVendida v) =>
        encargo.lineas.firstWhere((l) => l.id == v.id);
    if (!yaPaso) {
      if (dicha.lineas.any((v) => !suya(v).estado.abierta)) {
        return 'linea_cerrada';
      }
      if (dicha.lineas.any((v) => suya(v).precio != v.precio)) {
        return 'entrega_cambio';
      }
    }
    final lineas = [
      for (final v in dicha.lineas)
        LineaVendida.deJson({
          ...v.aJson(),
          'repetida': suya(v).estado == EstadoDeLinea.entregado,
        }),
    ];
    final vendido = lineas
        .where((l) => !l.repetida)
        .fold(Decimal.zero, (s, l) => s + l.total);
    final anticipo = dicha.pagado(FormaDePago.anticipo);
    final dichoFiado = dicha.pagado(FormaDePago.fiado);
    final dinero = dicha.total - anticipo - dichoFiado;
    final falta = vendido - dinero - anticipo;
    final fiado = falta < Decimal.zero
        ? Decimal.zero
        : (falta < dichoFiado ? falta : dichoFiado);
    final cliente = registrados.firstWhere((c) => c.id == encargo.clienteId);
    if (!yaPaso) {
      if (anticipo !=
          encargo.cuentaDe({for (final l in lineas) l.id}).anticipo) {
        return 'entrega_cambio';
      }
      if (fiado > Decimal.zero && !cliente.puedeFiar) return 'no_puede_fiar';
    }
    var nuevo = encargo.conVenta(
      Venta(
        id: dicha.id,
        numero: dicha.numero,
        usuario: dicha.usuario,
        vendidaEn: dicha.vendidaEn,
        lineas: lineas,
        pagos: dicha.pagos,
        anticipoUsado: vendido - dinero - fiado,
        saldoNuevo: dicha.saldoNuevo,
      ),
    );
    if (AnticipoDevuelto.deLaCola(op) case final devuelto?) {
      nuevo = nuevo.conDevuelto(AnticipoDevuelto.deJson(devuelto.aJson()));
    }
    _cambiar(nuevo);
    registrados = [
      for (final c in registrados)
        c.id == cliente.id ? c.conSaldo(c.saldo + fiado) : c,
    ];
    return null;
  }

  String? aplicarDevolucion(OperacionPendiente op) {
    final encargo = _encargo(op.datos['encargoId']);
    if (encargo == null) return 'encargo_desconocido';
    _cambiar(
      encargo.conDevuelto(
        AnticipoDevuelto.deJson(AnticipoDevuelto.deLaCola(op)!.aJson()),
      ),
    );
    return null;
  }

  Encargo? _encargo(Object? id) =>
      anotados.where((e) => e.id == id).firstOrNull;

  void _cambiar(Encargo nuevo) =>
      anotados = [for (final e in anotados) e.id == nuevo.id ? nuevo : e];

  void _siHayConexion() {
    if (!conectada) throw const SinConexion();
  }
}
