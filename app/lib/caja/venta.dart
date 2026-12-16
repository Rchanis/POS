import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';

/// No hay Turno abierto: hay que pedir el Fondo inicial y abrirlo antes de vender.
class SinTurnoAbierto implements Exception {
  const SinTurnoAbierto();
}

/// Al Dueño le falta un paso obligatorio de la Guía de inicio: todavía no se vende.
class GuiaPendiente implements Exception {
  const GuiaPendiente();
}

/// El pago del Negocio venció hace más de los días de gracia: se ve y se exporta, pero no se vende ni se abre Turno.
class NegocioEnSoloConsulta implements Exception {
  const NegocioEnSoloConsulta();
}

/// La Caja ya tiene un Turno abierto.
class TurnoYaAbierto implements Exception {
  const TurnoYaAbierto();
}

/// La Cantidad no es válida para la unidad (decimales de más) o es cero.
class CantidadNoPermitida implements Exception {
  const CantidadNoPermitida();
}

/// El Producto tiene Precio al vender: hay que pedir el total al agregarlo.
class NecesitaPrecio implements Exception {
  const NecesitaPrecio();
}

/// El código escaneado no es de ningún Producto ni Presentación.
class CodigoNoRegistrado implements Exception {
  const CodigoNoRegistrado(this.codigo);

  final String codigo;
}

/// Se escaneó un Producto con precio al vender: la pantalla pide el precio.
class PrecioAlVenderEscaneado implements Exception {
  const PrecioAlVenderEscaneado(this.producto);

  final Producto producto;
}

/// La Caja está esperando que alguien entre con su PIN.
class SinUsuario implements Exception {
  const SinUsuario();
}

class PinIncorrecto implements Exception {
  const PinIncorrecto(this.intentosRestantes);

  final int intentosRestantes;
}

/// Tras 5 PIN fallidos el Usuario queda bloqueado 5 minutos en esta Caja.
class UsuarioBloqueado implements Exception {
  const UsuarioBloqueado(this.hasta);

  final DateTime hasta;
}

/// La primera vez que un Usuario entra en esta Caja, el servidor verifica su PIN.
class PrimerInicioPideInternet implements Exception {
  const PrimerInicioPideInternet();
}

class PinInvalido implements Exception {
  const PinInvalido();
}

/// Quién autorizó una acción reservada: un Dueño, con su PIN en esta Caja o porque es él quien la usa.
class Autorizacion {
  const Autorizacion({required this.duenoId, required this.nombre});

  final String duenoId;
  final String nombre;
}

/// El Alta rápida la hace el Dueño; el Cajero solo con el ajuste encendido y Autorización del Dueño.
class AltaRapidaNoPermitida implements Exception {
  const AltaRapidaNoPermitida();
}

class FaltanDatos implements Exception {
  const FaltanDatos();
}

class VentaVacia implements Exception {
  const VentaVacia();
}

/// Lo pagado no alcanza para el total.
class PagoInsuficiente implements Exception {
  const PagoInsuficiente(this.falta);
  final Dinero falta;
}

/// Un pago que no se puede aceptar: método apagado o desconocido, o lo que no es efectivo pasa del total.
class PagoInvalido implements Exception {
  const PagoInvalido(this.motivo);
  final String motivo;
}

/// El método de pago pide Comprobante (foto o referencia) y no se capturó.
class FaltaComprobante implements Exception {
  const FaltaComprobante(this.metodo);
  final String metodo;
}

/// Un método de pago del Negocio.
class MetodoPago {
  const MetodoPago({required this.nombre, required this.encendido, required this.pideComprobante});

  factory MetodoPago.deJson(Map<String, Object?> j) => MetodoPago(
        nombre: j['nombre'] as String,
        encendido: j['encendido'] as bool? ?? true,
        pideComprobante: j['pideComprobante'] as bool? ?? false,
      );

  final String nombre;
  final bool encendido;
  final bool pideComprobante;

  Map<String, Object?> aJson() => {'nombre': nombre, 'encendido': encendido, 'pideComprobante': pideComprobante};
}

/// Comprobante de pago: número de referencia y foto (ruta local hasta que sube; en base64 al subir).
class ComprobantePago {
  const ComprobantePago({this.referencia, this.foto});

  factory ComprobantePago.deJson(Map<String, Object?> j) =>
      ComprobantePago(referencia: j['referencia'] as String?, foto: j['foto'] as String?);

  final String? referencia;
  final String? foto;

  bool get estaVacio => (referencia == null || referencia!.trim().isEmpty) && foto == null;

  Map<String, Object?> aJson() => {'referencia': referencia, 'foto': foto};
}

/// Una línea de la Venta en curso: una forma de venta de un Producto y su Cantidad.
class LineaEnCurso {
  LineaEnCurso({required this.forma, required this._cantidad, this.totalFijo, this.nota, this.precioCobrado});

  final FormaDeVenta forma;
  Cantidad _cantidad;

  /// En la venta por monto se cobra exactamente el monto pedido ("Q20 de clavo").
  Dinero? totalFijo;

  /// Nota de la línea, que sale en el Ticket ("flete a zona 7").
  final String? nota;

  /// Precio por unidad cobrado, cuando no es el de lista (Precio al vender o cambio de precio autorizado).
  Dinero? precioCobrado;

  /// Descuento en quetzales sobre la línea, con Autorización del Dueño.
  Dinero descuento = Dinero.cero;

  /// El Dueño que autorizó el cambio de precio o el descuento.
  String? autorizadoPor;

  /// El total antes del descuento.
  Dinero get subtotal => totalFijo ?? Precio.totalLinea(cantidad, precioCobrado ?? precio);

  Producto get producto => forma.producto;
  Cantidad get cantidad => _cantidad;

  /// Cambiar la Cantidad deja de ser venta por monto: el total vuelve a salir del precio.
  set cantidad(Cantidad nueva) {
    _cantidad = nueva;
    totalFijo = null;
  }

  String get descripcion => forma.nombrePropio == null ? producto.nombre : '${producto.nombre} (${forma.nombrePropio})';
  Unidad get unidad => forma.unidad;
  Dinero get precio => forma.precio;
  Dinero get total => subtotal - descuento;
}

/// La Venta que el Cajero está armando, antes de cobrar.
class VentaEnCurso {
  final lineas = <LineaEnCurso>[];

  /// A quién se le vende: Consumidor Final por defecto.
  Receptor receptor = const Receptor.consumidorFinal();

  /// El Cliente registrado que se eligió, si hay.
  ClienteCaja? cliente;

  Dinero get total => lineas.fold(Dinero.cero, (suma, l) => suma + l.total);
}

/// A quién se le vende: Consumidor Final (CF), NIT o CUI, con nombre. Sale en el Ticket.
class Receptor {
  const Receptor.consumidorFinal()
      : tipo = 'CF',
        documento = null,
        nombre = null;

  const Receptor.nit(String this.documento, String this.nombre) : tipo = 'NIT';

  const Receptor.cui(String this.documento, String this.nombre) : tipo = 'CUI';

  /// "CF", "NIT" o "CUI".
  final String tipo;
  final String? documento;
  final String? nombre;

  bool get esConsumidorFinal => tipo == 'CF';

  Map<String, Object?> aJson() => {
        'tipo': tipo,
        'documento': documento?.trim().toUpperCase(),
        'nombre': nombre?.trim(),
      };
}

/// Un Cliente como lo tiene la Caja.
class ClienteCaja {
  const ClienteCaja({
    required this.id,
    required this.nombre,
    required this.telefono,
    this.nitCui,
    this.nota,
    this.puedeFiar = false,
    this.saldo = Dinero.cero,
    this.saldoAl,
    this.limiteFiado,
  });

  factory ClienteCaja.deJson(Map<String, Object?> j) => ClienteCaja(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        telefono: j['telefono'] as String,
        nitCui: j['nitCui'] as String?,
        nota: j['nota'] as String?,
        puedeFiar: j['puedeFiar'] as bool? ?? false,
        saldo: Dinero.deQuetzales(j['saldo'] as num? ?? 0),
        saldoAl: j['saldoAl'] == null ? null : DateTime.parse(j['saldoAl'] as String),
        limiteFiado: j['limiteFiado'] == null ? null : Dinero.deQuetzales(j['limiteFiado'] as num),
      );

  /// Límite de Fiado opcional.
  final Dinero? limiteFiado;

  final String id;
  final String nombre;
  final String telefono;
  final String? nitCui;
  final String? nota;
  final bool puedeFiar;

  /// Lo que debe (negativo es Saldo a favor), según lo último que se supo del servidor o de esta Caja.
  final Dinero saldo;

  /// Cuándo se supo ese Saldo: sin conexión se muestra "Saldo al 15/12 6:40 AM".
  final DateTime? saldoAl;

  /// Su NIT o CUI como receptor: el CUI tiene 13 dígitos; lo demás se toma como NIT.
  Receptor get receptor {
    final documento = nitCui;
    if (documento == null || documento.isEmpty) return const Receptor.consumidorFinal();
    return RegExp(r'^\d{13}$').hasMatch(documento) ? Receptor.cui(documento, nombre) : Receptor.nit(documento, nombre);
  }

  Map<String, Object?> aJson() => {
        'id': id,
        'nombre': nombre,
        'telefono': telefono,
        'nitCui': nitCui,
        'nota': nota,
        'puedeFiar': puedeFiar,
        'saldo': saldo.quetzales,
        'saldoAl': saldoAl?.toIso8601String(),
        'limiteFiado': limiteFiado?.quetzales,
      };

  ClienteCaja conFiado() => ClienteCaja.deJson({...aJson(), 'puedeFiar': true});
}

class FiadoSinCliente implements Exception {
  const FiadoSinCliente();
}

/// Solo el Dueño activa "Puede fiar" en un Cliente.
class ClienteNoPuedeFiar implements Exception {
  const ClienteNoPuedeFiar();
}

/// A dónde va lo devuelto: regresa a Existencias o va a pérdida.
enum DestinoDevolucion { existencias, merma, vencido, dano }

/// Lo que se pide devolver de una línea de la Venta, en la unidad vendida.
class LineaADevolver {
  const LineaADevolver({required this.indice, required this.cantidad, required this.destino});

  final int indice;
  final Cantidad cantidad;
  final DestinoDevolucion destino;

  Map<String, Object?> aJson() => {'indice': indice, 'cantidad': cantidad.valor, 'destino': destino.name};
}

/// Una Devolución hecha: lo devuelto, al precio cobrado proporcional, y el dinero que salió del Turno.
class Devolucion {
  const Devolucion(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get ventaNumero => _json['ventaNumero'] as String;
  String get turnoId => _json['turnoId'] as String;
  String get metodo => _json['metodo'] as String;
  Dinero get monto => Dinero.deQuetzales(_json['monto'] as num);

  /// Lo que salió en dinero por [metodo]; con Fiado, lo demás bajó el Saldo del Cliente.
  Dinero get dinero => Dinero.deQuetzales(_json['dinero'] as num? ?? _json['monto'] as num);
  DateTime get fecha => DateTime.parse(_json['fecha'] as String);
  List<Map<String, Object?>> get lineas => (_json['lineas'] as List<Object?>).cast<Map<String, Object?>>();

  /// Si la Venta estaba facturada: "notaCredito" o "corregirFacturaDiaria", que queda en "Para facturar".
  String? get pendienteFel => _json['pendienteFel'] as String?;

  Map<String, Object?> aJson() => _json;
}

/// La Anulación necesita un motivo.
class FaltaMotivoDeAnulacion implements Exception {
  const FaltaMotivoDeAnulacion();
}

/// Con conexión no se acepta un Abono mayor que el [saldo] que tiene el servidor.
class AbonoMayorQueSaldo implements Exception {
  const AbonoMayorQueSaldo(this.saldo);

  final Dinero saldo;
}

/// Un Abono a la cuenta de un Cliente, numerado en la serie de la Caja. No se edita.
class Abono {
  const Abono(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get numero => _json['numero'] as String;
  String get clienteId => _json['clienteId'] as String;
  String get clienteNombre => _json['clienteNombre'] as String;
  String get metodo => _json['metodo'] as String;
  Dinero get monto => Dinero.deQuetzales(_json['monto'] as num);
  Dinero get saldoAnterior => Dinero.deQuetzales(_json['saldoAnterior'] as num);
  Dinero get saldoNuevo => Dinero.deQuetzales(_json['saldoNuevo'] as num);
  String get usuarioNombre => _json['usuarioNombre'] as String;
  DateTime get fechaHora => DateTime.parse(_json['fechaHora'] as String);

  Map<String, Object?> aJson() => _json;
}

/// El Negocio bloquea al pasar el Límite: [sePuedeFiar] es lo que todavía cabe; el resto va con otro método
/// o con Autorización del Dueño.
class LimiteDeFiadoExcedido implements Exception {
  const LimiteDeFiadoExcedido(this.sePuedeFiar);

  final Dinero sePuedeFiar;
}

/// Al registrar un Cliente: ya existe otro con ese teléfono. ¿Es el mismo?
class TelefonoRepetido implements Exception {
  const TelefonoRepetido(this.existente);

  final ClienteCaja existente;
}

/// Cómo se paga una parte de la Venta.
class Pago {
  const Pago({required this.metodo, required this.monto, this.recibido, this.comprobante});

  /// En efectivo: [recibido] es lo que entrega el Cliente; el monto aplicado se calcula al cobrar.
  factory Pago.efectivo(Dinero recibido) => Pago(metodo: metodoEfectivo, monto: recibido, recibido: recibido);

  factory Pago.deJson(Map<String, Object?> j) => Pago(
        metodo: j['metodo'] as String,
        monto: Dinero.deQuetzales(j['monto'] as num),
        recibido: j['recibido'] == null ? null : Dinero.deQuetzales(j['recibido'] as num),
        comprobante: j['comprobante'] == null ? null : ComprobantePago.deJson(j['comprobante'] as Map<String, Object?>),
      );

  static const metodoEfectivo = 'Efectivo';
  static const metodoFiado = 'Fiado';

  final String metodo;
  final Dinero monto;
  final Dinero? recibido;
  final ComprobantePago? comprobante;

  bool get esEfectivo => metodo == metodoEfectivo;

  Pago conMonto(Dinero nuevo) => Pago(metodo: metodo, monto: nuevo, recibido: recibido, comprobante: comprobante);

  Map<String, Object?> aJson() =>
      {'metodo': metodo, 'monto': monto.quetzales, 'recibido': recibido?.quetzales, 'comprobante': comprobante?.aJson()};
}

/// Una Venta cobrada y guardada en la Caja. Se guarda como JSON tal cual se sube al servidor.
class Venta {
  const Venta(this._json);

  final Map<String, Object?> _json;

  /// El último pendiente de FEL que dejó anular o devolver esta Venta ya facturada ("anularFel"…), si hay.
  String? get pendienteFel {
    final pendientes = (_json['pendientesFel'] as List<Object?>? ?? const []).cast<Map<String, Object?>>();
    return pendientes.isEmpty ? null : pendientes.last['tipo'] as String;
  }

  String get id => _json['id'] as String;
  String get numero => _json['numero'] as String;
  String get estado => _json['estado'] as String;
  String get turnoId => _json['turnoId'] as String;
  DateTime get fechaHora => DateTime.parse(_json['fechaHora'] as String);
  Dinero get total => Dinero.deQuetzales(_json['total'] as num);
  Dinero get vuelto => Dinero.deQuetzales(_json['vuelto'] as num);
  List<String> get marcas => (_json['marcas'] as List<Object?>).cast<String>();
  List<Pago> get pagos => [for (final p in (_json['pagos'] as List<Object?>)) Pago.deJson(p as Map<String, Object?>)];

  Map<String, Object?> aJson() => _json;
}
