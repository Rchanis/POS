import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';

/// Costo + porcentaje del Negocio, hacia arriba: al quetzal desde Q20 y a 50 centavos por debajo.
Decimal precioSugerido(Decimal costo, Decimal porcentaje) {
  final exacto = costo + (costo * porcentaje).shift(-2);
  if (exacto >= Decimal.fromInt(20)) return exacto.ceil();
  final dos = Decimal.fromInt(2);
  return ((exacto * dos).ceil() / dos).toDecimal();
}

const _fotoMaxima = 5 * 1024 * 1024;

/// http o https, con un sitio. Como en el servidor: `ejemplos/encargos.json` prueba los dos.
bool enlaceValido(String enlace) => switch (Uri.tryParse(enlace)) {
  final uri? =>
    (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty,
  null => false,
};

/// Las mismas reglas del servidor, para decirlo ahora y no cuando ya subió. Lanza [Rechazo].
void revisarFoto(Uint8List foto) {
  bool empieza(List<int> firma, [int desde = 0]) =>
      foto.length >= desde + firma.length &&
      [for (var i = 0; i < firma.length; i++) foto[desde + i] == firma[i]]
          .every((igual) => igual);
  final esFoto =
      empieza([0xff, 0xd8, 0xff]) ||
      empieza([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) ||
      (empieza('RIFF'.codeUnits) && empieza('WEBP'.codeUnits, 8));
  if (!esFoto) throw const Rechazo('foto_invalida');
  if (foto.length > _fotoMaxima) throw const Rechazo('foto_muy_grande');
}

/// Persona que le compra al Negocio.
class Cliente {
  const Cliente({
    required this.id,
    required this.nombre,
    required this.telefono,
  });

  factory Cliente.deJson(Map<String, dynamic> json) => Cliente(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    telefono: json['telefono'] as String,
  );

  final String id;
  final String nombre;
  final String telefono;

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'telefono': telefono,
  };
}

enum EstadoDeLinea {
  pendiente,
  comprado,
  tienda,
  entregado,
  cancelado;

  bool get abierta => this != entregado && this != cancelado;
}

/// El de un Encargo; no se guarda, se deduce de sus líneas.
enum EstadoDeEncargo {
  porComprar,
  enCamino,
  llegoUnaParte,
  listo,
  entregado,
  cancelado,
}

class CambioDePrecio {
  const CambioDePrecio({
    required this.usuario,
    required this.en,
    required this.antes,
    required this.despues,
  });

  factory CambioDePrecio.deJson(Map<String, dynamic> json) => CambioDePrecio(
    usuario: json['usuario'] as String,
    en: DateTime.parse(json['en'] as String),
    antes: Decimal.parse(json['antes'] as String),
    despues: Decimal.parse(json['despues'] as String),
  );

  final String usuario;
  final DateTime en;
  final Decimal antes;
  final Decimal despues;

  Map<String, dynamic> aJson() => {
    'usuario': usuario,
    'en': en.toIso8601String(),
    'antes': '$antes',
    'despues': '$despues',
  };
}

/// Una cosa del Encargo. Sin [productoId] es algo descrito con palabras.
class LineaDeEncargo {
  const LineaDeEncargo({
    required this.id,
    required this.descripcion,
    required this.cantidad,
    required this.precio,
    this.productoId,
    this.costoEstimado,
    this.costo,
    this.enlace,
    this.fotoId,
    this.estado = EstadoDeLinea.pendiente,
    this.cambios = const [],
    this.codigos = const [],
  });

  factory LineaDeEncargo.deJson(Map<String, dynamic> json) => LineaDeEncargo(
    id: json['id'] as String,
    productoId: json['productoId'] as String?,
    descripcion: json['descripcion'] as String,
    cantidad: Decimal.parse(json['cantidad'] as String),
    precio: Decimal.parse(json['precio'] as String),
    costoEstimado: switch (json['costoEstimado']) {
      final String costo => Decimal.parse(costo),
      _ => null,
    },
    costo: switch (json['costo']) {
      final String costo => Decimal.parse(costo),
      _ => null,
    },
    enlace: json['enlace'] as String?,
    fotoId: json['fotoId'] as String?,
    estado: EstadoDeLinea.values.byName(
      json['estado'] as String? ?? 'pendiente',
    ),
    cambios: [
      for (final c in json['cambios'] as List? ?? [])
        CambioDePrecio.deJson(c as Map<String, dynamic>),
    ],
    codigos: [
      for (final c in json['codigos'] as List? ?? [])
        CodigoEnProveedor.deJson(c as Map<String, dynamic>),
    ],
  );

  final String id;
  final String? productoId;
  final String descripcion;
  final Decimal cantidad;

  /// Por unidad.
  final Decimal precio;

  /// Por unidad. Solo lo ve el Dueño.
  final Decimal? costoEstimado;

  /// Lo que costó cada uno de verdad, cuando ya llegó y se sabe. Solo lo ve el Dueño.
  final Decimal? costo;
  final String? enlace;
  final String? fotoId;
  final EstadoDeLinea estado;

  /// Del más viejo al más nuevo.
  final List<CambioDePrecio> cambios;

  /// A lo más uno por Proveedor. Siempre vacío si es un Producto: los códigos son del Producto. Solo los ve el Dueño.
  final List<CodigoEnProveedor> codigos;

  Decimal get total => (cantidad * precio).round(scale: 2);

  LineaDeEncargo enEstado(EstadoDeLinea estado) => estado == this.estado
      ? this
      : LineaDeEncargo.deJson({...aJson(), 'estado': estado.name});

  LineaDeEncargo conCodigos(List<CodigoEnProveedor> codigos) =>
      LineaDeEncargo.deJson({
        ...aJson(),
        'codigos': [for (final c in codigos) c.aJson()],
      });

  /// Lo que se manda al anotar.
  Map<String, dynamic> datos() => {
    'id': id,
    'productoId': productoId,
    'descripcion': descripcion,
    'cantidad': '$cantidad',
    'precio': '$precio',
    'costoEstimado': costoEstimado?.toString(),
    'enlace': enlace,
    'fotoId': fotoId,
    if (codigos.isNotEmpty) 'codigos': [for (final c in codigos) c.aJson()],
  };

  Map<String, dynamic> aJson() => {
    ...datos(),
    'estado': estado.name,
    'costo': costo?.toString(),
    'cambios': [for (final c in cambios) c.aJson()],
  };
}

/// Lo que un Cliente pide y el Negocio todavía no le entrega.
class Encargo {
  const Encargo({
    required this.id,
    required this.clienteId,
    required this.anotadoEn,
    required this.lineas,
    this.anticipos = const [],
    this.nota,
    this.porSubir,
  });

  factory Encargo.deJson(Map<String, dynamic> json) => Encargo(
    id: json['id'] as String,
    clienteId: json['clienteId'] as String,
    nota: json['nota'] as String?,
    anotadoEn: DateTime.parse(json['anotadoEn'] as String),
    lineas: [
      for (final l in json['lineas'] as List)
        LineaDeEncargo.deJson(l as Map<String, dynamic>),
    ],
    anticipos: [
      for (final a in json['anticipos'] as List? ?? [])
        Anticipo.deJson(a as Map<String, dynamic>),
    ],
  );

  final String id;
  final String clienteId;
  final String? nota;
  final DateTime anotadoEn;
  final List<LineaDeEncargo> lineas;

  /// Del más viejo al más nuevo, con los que faltan por subir.
  final List<Anticipo> anticipos;

  /// La operación que lo lleva al servidor, mientras siga en este dispositivo.
  final OperacionPendiente? porSubir;

  Iterable<LineaDeEncargo> get _abiertas =>
      lineas.where((l) => l.estado.abierta);

  bool get abierto => _abiertas.isNotEmpty;

  EstadoDeEncargo get estado {
    bool hay(EstadoDeLinea estado) => lineas.any((l) => l.estado == estado);
    if (!abierto) {
      return hay(EstadoDeLinea.entregado)
          ? EstadoDeEncargo.entregado
          : EstadoDeEncargo.cancelado;
    }
    if (_abiertas.every((l) => l.estado == EstadoDeLinea.tienda)) {
      return EstadoDeEncargo.listo;
    }
    if (hay(EstadoDeLinea.tienda)) return EstadoDeEncargo.llegoUnaParte;
    return hay(EstadoDeLinea.comprado)
        ? EstadoDeEncargo.enCamino
        : EstadoDeEncargo.porComprar;
  }

  /// Lo que ya llegó y está apartado para el Cliente.
  Iterable<LineaDeEncargo> get enLaTienda =>
      lineas.where((l) => l.estado == EstadoDeLinea.tienda);

  /// Lo que pagaría el Cliente al llevarse lo que ya llegó: los Anticipos se usan enteros antes de cobrar el resto.
  Decimal get faltaPagarDeLoQueLlego => _noNegativo(
    enLaTienda.fold(Decimal.zero, (suma, l) => suma + l.total) - dejado,
  );

  /// Lo que vale lo que falta entregar.
  Decimal get totalPorEntregar =>
      _abiertas.fold(Decimal.zero, (suma, l) => suma + l.total);

  /// El dinero del Cliente que tiene el Negocio por este Encargo.
  Decimal get dejado => anticipos.fold(Decimal.zero, (s, a) => s + a.monto);

  /// Lo que falta pagar. El único lugar que lo calcula en la app; en el servidor es Encargo.Falta, y
  /// `ejemplos/anticipos.json` prueba los dos.
  Decimal get falta => _noNegativo(totalPorEntregar - dejado);

  /// Lo que el Cliente dejó de más: bajó el precio, o dos Cajas recibieron Anticipos sin conexión.
  Decimal get sobra => _noNegativo(dejado - totalPorEntregar);

  static Decimal _noNegativo(Decimal monto) =>
      monto < Decimal.zero ? Decimal.zero : monto;

  /// Lo que se manda al anotar, por la ruta o por la cola.
  Map<String, dynamic> datos() => {
    'clienteId': clienteId,
    'nota': nota,
    'anotadoEn': anotadoEn.toUtc().toIso8601String(),
    'lineas': [for (final l in lineas) l.datos()],
  };

  Map<String, dynamic> aJson() => {
    ...datos(),
    'id': id,
    'lineas': [for (final l in lineas) l.aJson()],
    'anticipos': [for (final a in anticipos) a.aJson()],
  };

  Encargo conAnticipos(List<Anticipo> anticipos) => Encargo(
    id: id,
    clienteId: clienteId,
    nota: nota,
    anotadoEn: anotadoEn,
    lineas: lineas,
    anticipos: anticipos,
    porSubir: porSubir,
  );

  Encargo conLineas(List<LineaDeEncargo> lineas) => Encargo(
    id: id,
    clienteId: clienteId,
    nota: nota,
    anotadoEn: anotadoEn,
    porSubir: porSubir,
    lineas: lineas,
    anticipos: anticipos,
  );

  /// Como lo ve [usuario]: el Cajero, sin costos ni códigos; el Dueño, sin códigos si la Función está apagada.
  Encargo para(Usuario usuario, {bool conCodigos = true}) => conLineas([
    for (final l in lineas)
      if (usuario.esDueno)
        conCodigos || l.codigos.isEmpty ? l : l.conCodigos(const [])
      else if (l.costoEstimado == null && l.costo == null && l.codigos.isEmpty)
        l
      else
        LineaDeEncargo.deJson({
          ...l.aJson(),
          'costoEstimado': null,
          'costo': null,
          'codigos': null,
        }),
  ]);
}
