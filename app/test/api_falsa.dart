import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/cola.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';

import 'api_cancelaciones_falsa.dart';
import 'api_codigos_falsa.dart';
import 'api_dinero_falsa.dart';
import 'api_inventario_falsa.dart';
import 'api_lista_falsa.dart';
import 'api_ventas_falsa.dart';
import 'api_viaje_falsa.dart';

const dueno = Usuario(negocioId: 'n1', id: 'u1', nombre: 'Ana', rol: Rol.dueno);
const cajero = Usuario(
  negocioId: 'n1',
  id: 'u2',
  nombre: 'Luis',
  rol: Rol.cajero,
);

/// La API en memoria. Con [conectada] en falso, todo falla como sin internet.
class ApiFalsa
    with
        ApiInventarioFalsa,
        ApiDeCodigosFalsa,
        ApiDeListaFalsa,
        ApiDeDineroFalsa,
        ApiDeViajeFalsa,
        ApiDeVentasFalsa,
        ApiDeCancelacionesFalsa
    implements Api {
  @override
  bool conectada = true;
  @override
  Set<Funcion> encendidas = {};
  Map<Funcion, Motivo> motivos = {};
  @override
  List<Producto> catalogo = [
    Producto(id: 'p1', nombre: 'Arroz 10 lb', precio: Decimal.parse('58.50')),
  ];

  /// Si no es nulo, cambiar una Función o bajar la configuración se rechaza con este código.
  String? rechazo;

  /// Lo que se espera antes de contestar la configuración.
  Future<void>? demora;

  /// Lo que se espera antes de contestar el cambio de una Función.
  Future<void>? demoraDeFuncion;

  @override
  Future<List<Usuario>> usuarios() async {
    _conexion();
    return [dueno, cajero];
  }

  @override
  Future<Configuracion> configuracion(Usuario usuario) async {
    _conexion();
    final respuesta = Configuracion(
      negocio: 'Mi Tienda',
      funciones: {...encendidas},
      conComprobante: {...conComprobante},
      limiteBloquea: limiteBloquea,
    );
    await demora;
    if (rechazo case final codigo?) throw Rechazo(codigo);
    return respuesta;
  }

  @override
  Future<List<Producto>> productos(Usuario usuario) async {
    _conexion();
    return [...catalogo];
  }

  @override
  List<Cliente> registrados = [
    Cliente(id: 'c1', nombre: 'Marta Pérez', telefono: '5555-0101'),
  ];

  /// Como los guarda el servidor, con costo.
  @override
  List<Encargo> anotados = [];
  Map<String, Uint8List> fotos = {};
  Decimal porcentaje = Decimal.fromInt(20);

  /// Lo que llegó por la cola: quién y qué id, también lo repetido y lo rechazado.
  List<(Usuario, String)> subidas = [];

  /// Con qué código se rechaza cada operación de la cola.
  Map<String, String> rechazosDeCola = {};

  /// Operaciones y fotos con las que el servidor falla (500).
  Set<String> fallas = {};

  /// Con [fallas], si alcanza a guardar la operación antes de fallar.
  bool fallaDespuesDeGuardar = false;

  /// Guarda lo que le llega, pero la respuesta se pierde.
  @override
  bool pierdeRespuestas = false;

  /// Lo que se espera antes de contestar la cola.
  Future<void>? demoraDeCola;

  /// Lo que se espera antes de contestar la ruta de anotar.
  Future<void>? demoraDeAnotar;

  void _responder() {
    if (pierdeRespuestas) throw const SinConexion();
  }

  void _guardarEncargo(String id, Map<String, dynamic> datos) {
    if (anotados.any((e) => e.id == id)) return;
    anotados = [
      Encargo.deJson({...datos, 'id': id}),
      ...anotados,
    ];
  }

  @override
  Future<List<Cliente>> clientes(Usuario usuario) async {
    _conexion();
    return [...registrados];
  }

  @override
  Future<Cliente> registrarCliente(
    Usuario usuario,
    Cliente cliente,
    bool aunqueSeRepita,
  ) async {
    _conexion();
    final repetido = registrados.where((c) => c.id == cliente.id).firstOrNull;
    if (repetido != null) return repetido;
    final mismo = registrados
        .where((c) => c.telefono == cliente.telefono)
        .firstOrNull;
    if (mismo != null && !aunqueSeRepita) return mismo;
    registrados = [...registrados, cliente];
    return cliente;
  }

  @override
  Future<List<Encargo>> encargos(Usuario usuario) async {
    _conexion();
    return [for (final e in anotados) e.para(usuario, conCodigos: conCodigos)];
  }

  @override
  Future<Encargo> anotarEncargo(Usuario usuario, Encargo encargo) async {
    _conexion();
    await demoraDeAnotar;
    if (fallas.contains(encargo.id)) throw const FallaDelServidor();
    if (!encendidas.contains(Funcion.encargos)) {
      throw const Rechazo('funcion_apagada');
    }
    _guardarEncargo(encargo.id, encargo.datos());
    _responder();
    return anotados
        .firstWhere((e) => e.id == encargo.id)
        .para(usuario, conCodigos: conCodigos);
  }

  @override
  Future<Encargo> cambiarPrecio(
    Usuario usuario,
    String encargoId,
    String lineaId,
    Decimal precio,
    Decimal antes,
  ) async {
    _conexion();
    if (rechazo case final codigo?) throw Rechazo(codigo);
    final json = anotados.firstWhere((e) => e.id == encargoId).aJson();
    for (final l in json['lineas'] as List<Map<String, dynamic>>) {
      if (l['id'] != lineaId) continue;
      if (const ['entregado', 'cancelado'].contains(l['estado'])) {
        throw const Rechazo('linea_cerrada');
      }
      if (l['precio'] == '$precio') continue;
      if (l['precio'] != '$antes') throw const Rechazo('precio_ya_cambio');
      (l['cambios'] as List).add({
        'usuario': usuario.nombre,
        'en': '2027-01-09T16:00:00Z',
        'antes': l['precio'],
        'despues': '$precio',
      });
      l['precio'] = '$precio';
    }
    final nuevo = Encargo.deJson(json);
    anotados = [for (final e in anotados) e.id == encargoId ? nuevo : e];
    return nuevo.para(usuario, conCodigos: conCodigos);
  }

  /// Lo que se espera antes de contestar "Llegó".
  Future<void>? demoraDeLlego;

  /// Cuántas veces llegó a pedirse "Llegó".
  int llegadas = 0;

  @override
  Future<Encargo> marcarLlego(
    Usuario usuario,
    String encargoId,
    String lineaId,
  ) async {
    _conexion();
    llegadas++;
    await demoraDeLlego;
    final json = anotados.firstWhere((e) => e.id == encargoId).aJson();
    final linea = (json['lineas'] as List<Map<String, dynamic>>).firstWhere(
      (l) => l['id'] == lineaId,
    );
    if (const ['entregado', 'cancelado'].contains(linea['estado'])) {
      throw const Rechazo('linea_cerrada');
    }
    linea['estado'] = 'tienda';
    final nuevo = Encargo.deJson(json);
    anotados = [for (final e in anotados) e.id == encargoId ? nuevo : e];
    return nuevo.para(usuario, conCodigos: conCodigos);
  }

  @override
  Future<void> subirFoto(Usuario usuario, String id, Uint8List foto) async {
    _conexion();
    if (fallas.contains(id)) throw const FallaDelServidor();
    fotos.putIfAbsent(id, () => foto);
  }

  @override
  Future<Uint8List> foto(Usuario usuario, String id) async {
    _conexion();
    return fotos[id] ?? (throw const Rechazo('foto_desconocida'));
  }

  @override
  Future<Decimal> porcentajeSugerido(Usuario usuario) async {
    _conexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    return porcentaje;
  }

  @override
  Future<void> cambiarPorcentaje(Usuario usuario, Decimal nuevo) async {
    _conexion();
    porcentaje = nuevo;
  }

  @override
  Future<String?> subirOperacion(OperacionPendiente operacion) async {
    _conexion();
    subidas.add((operacion.usuario, operacion.id));
    tiposSubidos.add(operacion.tipo);
    await demoraDeCola;
    if (pierdeCancelaciones && operacion.tipo == 'cancelacion') {
      throw const SinConexion();
    }
    if (rechazosDeCola[operacion.id] case final codigo?) return codigo;
    if (operacion.fotos.any((f) => !fotos.containsKey(f))) {
      return 'foto_desconocida';
    }
    final falla = fallas.contains(operacion.id);
    if (operacion.tipo == 'encargo' && (!falla || fallaDespuesDeGuardar)) {
      _guardarEncargo(operacion.id, operacion.datos);
    }
    if (!falla || fallaDespuesDeGuardar) {
      final rechazo = switch (operacion.tipo) {
        'turno' => _abrirTurno(operacion),
        'corte' => _cortar(operacion),
        'anticipo' => _guardarAnticipo(operacion),
        'salida_de_efectivo' || 'gasto' => guardarDinero(operacion),
        'venta' => aplicarVenta(operacion),
        'devolucion_de_anticipo' => aplicarDevolucion(operacion),
        'cancelacion' => aplicarCancelacion(operacion),
        'anticipo_con_saldo_a_favor' => _guardarAnticipo(operacion),
        _ => null,
      };
      if (rechazo != null) return rechazo;
    }
    if (operacion.tipo == 'lista_de_compras' && !falla) {
      final rechazo = aplicarALaLista(
        operacion.id,
        CambioDeLista.deJson(operacion.datos),
      );
      if (rechazo != null) return rechazo;
    }
    if (falla) throw const FallaDelServidor();
    _responder();
    return null;
  }

  Set<MetodoDePago> conComprobante = {};

  /// Por id: su serie.
  Map<String, String> cajas = {};

  /// Por id: lo que se mandó al abrirlo y al cortarlo.
  @override
  Map<String, Map<String, dynamic>> turnos = {};

  /// Lo que se espera antes de contestar la ruta de recibir un Anticipo.
  Future<void>? demoraDeAnticipo;

  /// Los tipos de lo que llegó por la cola, en orden.
  List<String> tiposSubidos = [];

  @override
  Future<CajaRegistrada> registrarCaja(Usuario usuario, String id) async {
    _conexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    final serie = cajas.putIfAbsent(id, () => 'C${cajas.length + 1}');
    _responder();
    return CajaRegistrada(
      id: id,
      nombre: 'Caja ${serie.substring(1)}',
      serie: serie,
    );
  }

  @override
  Future<Set<MetodoDePago>> pedirComprobante(
    Usuario usuario,
    MetodoDePago metodo,
    bool pedir,
  ) async {
    _conexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    pedir ? conComprobante.add(metodo) : conComprobante.remove(metodo);
    return {...conComprobante};
  }

  @override
  Future<Encargo> recibirAnticipo(OperacionPendiente anticipo) async {
    _conexion();
    await demoraDeAnticipo;
    final encargo = anotados.firstWhere(
      (e) => e.id == anticipo.datos['encargoId'],
    );
    if (Anticipo.deLaCola(anticipo).monto > encargo.falta) {
      throw const Rechazo('anticipo_de_mas');
    }
    final conLoDelServidor = OperacionPendiente(
      id: anticipo.id,
      usuario: anticipo.usuario,
      tipo: anticipo.tipo,
      datos: {
        ...anticipo.datos,
        'total': '${encargo.totalPorEntregar}',
        'dejado': '${encargo.dejado + Anticipo.deLaCola(anticipo).monto}',
      },
    );
    if (_guardarAnticipo(conLoDelServidor) case final codigo?) {
      throw Rechazo(codigo);
    }
    _responder();
    return anotados
        .firstWhere((e) => e.id == encargo.id)
        .para(anticipo.usuario, conCodigos: conCodigos);
  }

  String? _abrirTurno(OperacionPendiente op) {
    if (turnos.containsKey(op.id)) return null;
    if (!cajas.containsKey(op.datos['cajaId'])) return 'caja_desconocida';
    if (turnos.values.any(
      (t) => t['cajaId'] == op.datos['cajaId'] && t['contado'] == null,
    )) {
      return 'turno_abierto';
    }
    turnos[op.id] = {...op.datos};
    return null;
  }

  String? _cortar(OperacionPendiente op) {
    final turno = turnos[op.datos['turnoId']];
    if (turno == null) return 'turno_desconocido';
    if (turno['contado'] == null) turno.addAll(op.datos);
    return null;
  }

  String? _guardarAnticipo(OperacionPendiente op) {
    final anticipo = Anticipo.deJson(Anticipo.deLaCola(op).aJson());
    final guardados = [for (final e in anotados) ...e.anticipos];
    final ventas = [for (final e in anotados) ...e.ventas];
    if (guardados.any((a) => a.id == anticipo.id)) return null;
    if (!turnos.containsKey(op.datos['turnoId'])) return 'turno_desconocido';
    if (anotados.every((e) => e.id != op.datos['encargoId'])) {
      return 'encargo_desconocido';
    }
    if (guardados.any((a) => a.numero == anticipo.numero) ||
        ventas.any((v) => v.numero == anticipo.numero)) {
      return 'numero_repetido';
    }
    if (anticipo.metodo == MetodoDePago.saldoAFavor) {
      final encargo = anotados.firstWhere((e) => e.id == op.datos['encargoId']);
      if (anticipo.monto > encargo.falta) return 'anticipo_de_mas';
      if (!usarSaldo(encargo.clienteId, anticipo.monto)) {
        return 'saldo_a_favor_no_alcanza';
      }
    }
    anotados = [
      for (final e in anotados)
        e.id == op.datos['encargoId']
            ? e.conAnticipos([...e.anticipos, anticipo])
            : e,
    ];
    return null;
  }

  @override
  Future<List<EstadoFuncion>> funciones(Usuario usuario) async {
    _conexion();
    return [
      for (final f in Funcion.values)
        EstadoFuncion(
          funcion: f,
          encendida: encendidas.contains(f),
          motivo: motivos[f],
        ),
    ];
  }

  @override
  Future<List<EstadoFuncion>> cambiarFuncion(
    Usuario usuario,
    Funcion funcion,
    bool encendida,
  ) async {
    _conexion();
    if (rechazo case final codigo?) throw Rechazo(codigo);
    encendida ? encendidas.add(funcion) : encendidas.remove(funcion);
    final estados = await funciones(usuario);
    await demoraDeFuncion;
    return estados;
  }

  void _conexion() {
    if (!conectada) throw const SinConexion();
  }
}
