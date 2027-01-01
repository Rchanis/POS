import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api.dart';
import 'cancelacion.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';
import 'venta.dart';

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
    this.puedeFiar = false,
    this.limite,
    this._saldo,
    this.saldoEn,
  });

  factory Cliente.deJson(Map<String, dynamic> json) => Cliente(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    telefono: json['telefono'] as String,
    puedeFiar: json['puedeFiar'] as bool? ?? false,
    limite: switch (json['limite']) {
      final String limite => Decimal.parse(limite),
      _ => null,
    },
    saldo: switch (json['saldo']) {
      final String saldo => Decimal.parse(saldo),
      _ => null,
    },
    saldoEn: switch (json['saldoEn']) {
      final String en => DateTime.parse(en),
      _ => null,
    },
  );

  final String id;
  final String nombre;
  final String telefono;

  /// Lo decide el Dueño.
  final bool puedeFiar;

  /// El de Fiado. Nulo: no tiene.
  final Decimal? limite;
  final Decimal? _saldo;

  /// Lo que debe por Fiados, hasta donde sabe la Caja. Negativo: Saldo a favor.
  Decimal get saldo => _saldo ?? Decimal.zero;

  /// Lo que puede usar en otro Encargo, aunque no tenga "Puede fiar".
  Decimal get aFavor => saldo < Decimal.zero ? -saldo : Decimal.zero;

  /// Cuándo dijo el servidor ese Saldo.
  final DateTime? saldoEn;

  /// Si fiarle [monto] lo deja debiendo más de su Límite.
  bool pasaDelLimite(Decimal monto) =>
      limite != null && saldo + monto > limite!;

  Cliente conSaldo(Decimal saldo) => Cliente(
    id: id,
    nombre: nombre,
    telefono: telefono,
    puedeFiar: puedeFiar,
    limite: limite,
    saldo: saldo,
    saldoEn: saldoEn,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'telefono': telefono,
    'puedeFiar': puedeFiar,
    'limite': limite?.toString(),
    'saldo': '$saldo',
    'saldoEn': saldoEn?.toUtc().toIso8601String(),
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
    this.enExistencias = false,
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
    enExistencias: json['enExistencias'] as bool? ?? false,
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

  /// Ya estaba en la tienda al cancelar y entró a Existencias. Entregada, otra Caja la había entregado antes de saberlo.
  final bool enExistencias;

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
    'enExistencias': enExistencias,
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
    this.ventas = const [],
    this.devueltos = const [],
    this.cancelacion,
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
    ventas: [
      for (final v in json['ventas'] as List? ?? [])
        Venta.deJson(v as Map<String, dynamic>),
    ],
    devueltos: [
      for (final d in json['devueltos'] as List? ?? [])
        AnticipoDevuelto.deJson(d as Map<String, dynamic>),
    ],
    cancelacion: switch (json['cancelacion']) {
      final Map<String, dynamic> c => Cancelacion.deJson(c),
      _ => null,
    },
  );

  final String id;
  final String clienteId;
  final String? nota;
  final DateTime anotadoEn;
  final List<LineaDeEncargo> lineas;

  /// Del más viejo al más nuevo, con los que faltan por subir.
  final List<Anticipo> anticipos;

  /// Sus entregas, también las que faltan por subir.
  final List<Venta> ventas;

  /// Lo que sobró y regresó al Cliente, también lo que falta por subir.
  final List<AnticipoDevuelto> devueltos;

  /// Nula si no se ha cancelado.
  final Cancelacion? cancelacion;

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

  /// El dinero del Cliente que queda en este Encargo: sus Anticipos, menos lo usado en entregas, lo devuelto y
  /// lo que se quedó la tienda. Negativo: dos Cajas sin conexión usaron o devolvieron lo mismo, y eso falta cobrarlo.
  Decimal get dejado => _sinUsar - quedado;

  /// Lo que se quedó la tienda al cancelar. Baja si una entrega sin conexión que llega después usó ese dinero.
  Decimal get quedado {
    final c = cancelacion;
    if (c?.destino != DestinoDelAnticipo.quedarse) return Decimal.zero;
    final hay = _noNegativo(_sinUsar);
    return hay < c!.monto ? hay : c.monto;
  }

  /// Lo [dejado] por método, para devolverlo como se pagó: se usa primero el Anticipo más viejo, así que quedan los más
  /// nuevos. Lo que no venga de un Anticipo se devuelve en efectivo.
  Map<MetodoDePago, Decimal> get comoLoPago {
    Decimal menor(Decimal uno, Decimal otro) => uno < otro ? uno : otro;
    final queda = <MetodoDePago, Decimal>{};
    for (final a in anticipos) {
      queda[a.metodo] = (queda[a.metodo] ?? Decimal.zero) + a.monto;
    }
    for (final d in devueltos) {
      queda[d.metodo] = (queda[d.metodo] ?? Decimal.zero) - d.monto;
    }
    var falta = _noNegativo(dejado);
    final partes = <MetodoDePago, Decimal>{};
    void tomar(MetodoDePago metodo, Decimal monto) {
      if (monto <= Decimal.zero) return;
      partes[metodo] = (partes[metodo] ?? Decimal.zero) + monto;
      falta -= monto;
    }

    for (final a in anticipos.reversed) {
      final monto = menor(menor(a.monto, falta), queda[a.metodo]!);
      tomar(a.metodo, monto);
      queda[a.metodo] = queda[a.metodo]! - _noNegativo(monto);
    }
    tomar(MetodoDePago.efectivo, falta);
    return partes;
  }

  Decimal get _sinUsar =>
      anticipos.fold(Decimal.zero, (s, a) => s + a.monto) -
      ventas.fold(Decimal.zero, (s, v) => s + v.anticipoUsado) -
      devueltos.fold(Decimal.zero, (s, d) => s + d.monto);

  /// Lo que se cobraría por entregar ahora las líneas con esos [ids].
  CuentaDeEntrega cuentaDe(Set<String> ids) {
    final total = lineas
        .where((l) => ids.contains(l.id))
        .fold(Decimal.zero, (s, l) => s + l.total);
    final hay = _noNegativo(dejado);
    final anticipo = hay < total ? hay : total;
    final quedan = [
      for (final l in _abiertas)
        if (!ids.contains(l.id)) l,
    ];
    return CuentaDeEntrega(
      total: total,
      anticipo: anticipo,
      sobra: quedan.isEmpty ? hay - anticipo : Decimal.zero,
      quedan: quedan,
    );
  }

  /// Lo que falta pagar. El único lugar que lo calcula en la app; en el servidor es Encargo.Falta, y
  /// `ejemplos/anticipos.json` prueba los dos.
  Decimal get falta => _noNegativo(totalPorEntregar - dejado);

  /// Lo que el Cliente dejó de más: bajó el precio, o dos Cajas sin conexión recibieron Anticipos o cobraron lo mismo.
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
    'ventas': [for (final v in ventas) v.aJson()],
    'devueltos': [for (final d in devueltos) d.aJson()],
    'cancelacion': cancelacion?.aJson(),
  };

  /// Con otros de los que se dicen; lo demás queda igual.
  Encargo conMovimientos({
    List<LineaDeEncargo>? lineas,
    List<Anticipo>? anticipos,
    List<Venta>? ventas,
    List<AnticipoDevuelto>? devueltos,
    Cancelacion? cancelacion,
  }) => Encargo(
    id: id,
    clienteId: clienteId,
    nota: nota,
    anotadoEn: anotadoEn,
    lineas: lineas ?? this.lineas,
    anticipos: anticipos ?? this.anticipos,
    ventas: ventas ?? this.ventas,
    devueltos: devueltos ?? this.devueltos,
    cancelacion: cancelacion ?? this.cancelacion,
    porSubir: porSubir,
  );

  Encargo conAnticipos(List<Anticipo> anticipos) =>
      conMovimientos(anticipos: anticipos);

  Encargo conLineas(List<LineaDeEncargo> lineas) =>
      conMovimientos(lineas: lineas);

  /// Después de una entrega. Si ya la tenía, es el mismo.
  Encargo conVenta(Venta venta) => ventas.any((v) => v.id == venta.id)
      ? this
      : conMovimientos(
          lineas: [
            for (final l in lineas)
              venta.lineas.any((v) => v.id == l.id)
                  ? l.enEstado(EstadoDeLinea.entregado)
                  : l,
          ],
          ventas: [...ventas, venta],
        );

  Encargo conDevuelto(AnticipoDevuelto devuelto) =>
      devueltos.any((d) => d.id == devuelto.id)
      ? this
      : conMovimientos(devueltos: [...devueltos, devuelto]);

  /// Después de cancelarlo. Si ya lo estaba, es el mismo.
  Encargo conCancelacion(
    Cancelacion cancelacion,
    List<AnticipoDevuelto> devueltos,
  ) => this.cancelacion != null
      ? this
      : conMovimientos(
          lineas: [
            for (final l in lineas)
              l.estado.abierta
                  ? LineaDeEncargo.deJson({
                      ...l.aJson(),
                      'estado': EstadoDeLinea.cancelado.name,
                      'enExistencias': l.estado == EstadoDeLinea.tienda,
                    })
                  : l,
          ],
          devueltos: [...this.devueltos, ...devueltos],
          cancelacion: cancelacion,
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
