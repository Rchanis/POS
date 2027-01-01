import 'package:decimal/decimal.dart';

import 'api.dart';
import 'api_inventario.dart';
import 'codigos_del_proveedor.dart';
import 'dinero_del_viaje.dart';
import 'encargo.dart';
import 'inventario.dart';
import 'precio_confirmado.dart';
import 'revision_de_precios.dart';

/// Una cosa de la Lista de compras: una línea de un Encargo, o un Producto para la tienda.
typedef Cosa = ({String? encargoId, String? lineaId, String? productoId});

Cosa cosaDeEncargo(String encargoId, String lineaId) =>
    (encargoId: encargoId, lineaId: lineaId, productoId: null);

Cosa cosaDeLaTienda(String productoId) =>
    (encargoId: null, lineaId: null, productoId: productoId);

Cosa cosaDeJson(Map<String, dynamic> json) => (
  encargoId: json['encargoId'] as String?,
  lineaId: json['lineaId'] as String?,
  productoId: json['productoId'] as String?,
);

Map<String, dynamic> cosaAJson(Cosa cosa) => {
  'encargoId': cosa.encargoId,
  'lineaId': cosa.lineaId,
  'productoId': cosa.productoId,
};

enum EstadoEnLista { porComprar, comprado, noHabia }

/// Lo demás solo va con [EstadoEnLista.comprado], y ya no cambia con lo que sugiera la lista.
class Marca {
  const Marca(this.estado, {this.cantidad, this.proveedorId, this.precio});

  factory Marca.deJson(Map<String, dynamic> json) => Marca(
    EstadoEnLista.values.byName(json['estado'] as String),
    cantidad: _decimal(json['cantidad']),
    proveedorId: json['proveedorId'] as String?,
    precio: _decimal(json['precio']),
  );

  final EstadoEnLista estado;

  /// Solo de lo de la tienda: la de un Encargo es la de su línea.
  final Decimal? cantidad;
  final String? proveedorId;

  /// Lo que de verdad se pagó por cada uno, si se escribió.
  final Decimal? precio;

  Map<String, dynamic> aJson() => {
    'estado': estado.name,
    'cantidad': cantidad?.toString(),
    'proveedorId': proveedorId,
    'precio': precio?.toString(),
  };
}

/// Cuánto comprar para la tienda (nula: lo que sugiera la lista) y si se agregó a mano.
class DeLaTienda {
  const DeLaTienda({this.cantidad, required this.agregado});

  factory DeLaTienda.deJson(Map<String, dynamic> json) => DeLaTienda(
    cantidad: _decimal(json['cantidad']),
    agregado: json['agregado'] as bool,
  );

  final Decimal? cantidad;
  final bool agregado;

  Map<String, dynamic> aJson() => {
    'cantidad': cantidad?.toString(),
    'agregado': agregado,
  };
}

/// Un cambio a una cosa del Viaje abierto. En cada parte gana el hecho más tarde, no el que llega de último.
class CambioDeLista {
  const CambioDeLista({
    required this.cosa,
    required this.en,
    this.viajeId,
    this.marca,
    this.proveedorId,
    this.deLaTienda,
  });

  factory CambioDeLista.deJson(Map<String, dynamic> json) => CambioDeLista(
    cosa: cosaDeJson(json),
    en: DateTime.parse(json['en'] as String),
    viajeId: json['viajeId'] as String?,
    marca: _objeto(json['marca'], Marca.deJson),
    proveedorId: json['proveedorId'] as String?,
    deLaTienda: _objeto(json['deLaTienda'], DeLaTienda.deJson),
  );

  final Cosa cosa;
  final DateTime en;

  /// El Viaje que se veía al hacerlo: si sube cuando ya se cerró, no cae en el siguiente. Nulo: el primero.
  final String? viajeId;
  final Marca? marca;
  final String? proveedorId;
  final DeLaTienda? deLaTienda;

  /// Todo lo que cambiaba [otro] también lo cambia este.
  bool reemplazaA(CambioDeLista otro) =>
      cosa == otro.cosa &&
      (otro.marca == null || marca != null) &&
      (otro.proveedorId == null || proveedorId != null) &&
      (otro.deLaTienda == null || deLaTienda != null);

  Map<String, dynamic> aJson() => {
    ...cosaAJson(cosa),
    'en': en.toUtc().toIso8601String(),
    'viajeId': viajeId,
    'marca': marca?.aJson(),
    'proveedorId': proveedorId,
    'deLaTienda': deLaTienda?.aJson(),
  };
}

/// Lo guardado de una cosa en el Viaje abierto, con la hora del último cambio de cada parte.
class LineaDelViaje {
  const LineaDelViaje(
    this.cosa, {
    this.marca,
    this.marcaEn,
    this.compradoEn,
    this.proveedorId,
    this.proveedorEn,
    this.deLaTienda,
    this.deLaTiendaEn,
  });

  factory LineaDelViaje.deJson(Map<String, dynamic> json) => LineaDelViaje(
    cosaDeJson(json),
    marca: _objeto(json['marca'], Marca.deJson),
    marcaEn: _momento(json['marcaEn']),
    compradoEn: _momento(json['compradoEn']),
    proveedorId: json['proveedorId'] as String?,
    proveedorEn: _momento(json['proveedorEn']),
    deLaTienda: _objeto(json['deLaTienda'], DeLaTienda.deJson),
    deLaTiendaEn: _momento(json['deLaTiendaEn']),
  );

  final Cosa cosa;
  final Marca? marca;
  final DateTime? marcaEn;

  /// Desde cuándo está comprada con ese Proveedor, aunque el Proveedor se diga después o se corrija el
  /// precio. Nulo si no lo está.
  final DateTime? compradoEn;

  /// Con quién se va a comprar en este Viaje, si se cambió.
  final String? proveedorId;
  final DateTime? proveedorEn;
  final DeLaTienda? deLaTienda;
  final DateTime? deLaTiendaEn;

  bool get comprada => marca?.estado == EstadoEnLista.comprado;

  /// Cómo queda con un cambio hecho en este dispositivo, que siempre es más nuevo que lo que se veía.
  LineaDelViaje con(CambioDeLista cambio) => LineaDelViaje(
    cosa,
    marca: cambio.marca ?? marca,
    marcaEn: cambio.marca == null ? marcaEn : cambio.en,
    compradoEn: switch (cambio.marca) {
      null => compradoEn,
      Marca(estado: EstadoEnLista.comprado, :final proveedorId) =>
        comprada &&
                (marca!.proveedorId == null ||
                    marca!.proveedorId == proveedorId)
            ? compradoEn
            : cambio.en,
      _ => null,
    },
    proveedorId: cambio.proveedorId ?? proveedorId,
    proveedorEn: cambio.proveedorId == null ? proveedorEn : cambio.en,
    deLaTienda: cambio.deLaTienda ?? deLaTienda,
    deLaTiendaEn: cambio.deLaTienda == null ? deLaTiendaEn : cambio.en,
  );

  Map<String, dynamic> aJson() => {
    ...cosaAJson(cosa),
    'marca': marca?.aJson(),
    'marcaEn': marcaEn?.toIso8601String(),
    'compradoEn': compradoEn?.toIso8601String(),
    'proveedorId': proveedorId,
    'proveedorEn': proveedorEn?.toIso8601String(),
    'deLaTienda': deLaTienda?.aJson(),
    'deLaTiendaEn': deLaTiendaEn?.toIso8601String(),
  };
}

/// Lo que baja para calcular la lista sin conexión. Los Encargos y el catálogo bajan aparte.
class DatosDeLista {
  const DatosDeLista({
    this.viajeId,
    this.lineas = const {},
    this.proveedores = const DatosDeCompras([], []),
    this.existencias = const {},
    this.minimos = const {},
    this.codigos = const {},
    this.dinero = const DineroDelViaje(),
    this.confirmados = const [],
  });

  factory DatosDeLista.deJson(Map<String, dynamic> json) => DatosDeLista(
    viajeId: json['viajeId'] as String?,
    lineas: {
      for (final l in _lista(json['lineas'], LineaDelViaje.deJson)) l.cosa: l,
    },
    proveedores: DatosDeCompras(
      _lista(json['proveedores'], Proveedor.deJson),
      _lista(json['deProductos'], ProveedorDeProducto.deJson),
    ),
    existencias: _cantidades(json['existencias']),
    minimos: _cantidades(json['minimos']),
    codigos: {
      // Falta en lo que guardó una versión anterior de la app.
      for (final MapEntry(:key, :value)
          in (json['codigos'] as Map<String, dynamic>? ?? const {}).entries)
        key: _lista(value, CodigoEnProveedor.deJson),
    },
    dinero:
        _objeto(json['dinero'], DineroDelViaje.deJson) ??
        const DineroDelViaje(),
    confirmados: _lista(
      json['confirmados'] ?? const [],
      PrecioConfirmado.deJson,
    ),
  );

  /// Solo lo que alguien cambió en el Viaje abierto.
  final Map<Cosa, LineaDelViaje> lineas;
  final DatosDeCompras proveedores;

  /// Por id de Producto; el que falta no ha tenido movimientos.
  final Map<String, Decimal> existencias;

  /// Por id de Producto; el que falta no tiene Mínimo.
  final Map<String, Decimal> minimos;

  /// El abierto; nulo si todavía no hay ninguno.
  final String? viajeId;

  /// Por id de Producto. Se leen con CodigosDeCaja, que sabe quién los ve.
  final Map<String, List<CodigoEnProveedor>> codigos;

  /// El del Viaje abierto. Se lee con DineroDeCaja, que agrega lo que falta por subir.
  final DineroDelViaje dinero;

  /// Del más viejo al más nuevo. Se leen con ConfirmadosDeCaja, que sabe cuál se usa.
  final List<PrecioConfirmado> confirmados;

  DatosDeLista conLinea(LineaDelViaje linea) =>
      _con(lineas: {...lineas, linea.cosa: linea});

  DatosDeLista conMinimo(String productoId, Decimal? minimo) => _con(
    minimos: {...minimos}
      ..remove(productoId)
      ..addAll({productoId: ?minimo}),
  );

  DatosDeLista conCodigoDeProducto(
    String productoId,
    String proveedorId,
    String? codigo,
  ) => _con(
    codigos: {
      ...codigos,
      productoId: conCodigo(codigos[productoId] ?? [], proveedorId, codigo),
    },
  );

  DatosDeLista conDinero(DineroDelViaje dinero) => _con(dinero: dinero);

  DatosDeLista conConfirmado(PrecioConfirmado confirmado) =>
      _con(confirmados: [...confirmados, confirmado]);

  DatosDeLista _con({
    Map<Cosa, LineaDelViaje>? lineas,
    Map<String, Decimal>? minimos,
    Map<String, List<CodigoEnProveedor>>? codigos,
    DineroDelViaje? dinero,
    List<PrecioConfirmado>? confirmados,
  }) => DatosDeLista(
    viajeId: viajeId,
    lineas: lineas ?? this.lineas,
    proveedores: proveedores,
    existencias: existencias,
    minimos: minimos ?? this.minimos,
    codigos: codigos ?? this.codigos,
    dinero: dinero ?? this.dinero,
    confirmados: confirmados ?? this.confirmados,
  );

  Map<String, dynamic> aJson() => {
    'viajeId': viajeId,
    'lineas': [for (final l in lineas.values) l.aJson()],
    'proveedores': [for (final p in proveedores.proveedores) p.aJson()],
    'deProductos': [for (final p in proveedores.deProductos) p.aJson()],
    'existencias': existencias.map((id, c) => MapEntry(id, '$c')),
    'minimos': minimos.map((id, c) => MapEntry(id, '$c')),
    'codigos': codigos.map(
      (id, suyos) => MapEntry(id, [for (final c in suyos) c.aJson()]),
    ),
    'dinero': dinero.aJson(),
    'confirmados': [for (final c in confirmados) c.aJson()],
  };
}

/// En o bajo su Mínimo. Sin Mínimo, solo si las Existencias son negativas.
bool existenciasBajas(Decimal hay, Decimal? minimo) =>
    minimo == null ? hay < Decimal.zero : hay <= minimo;

/// Para quedar con el doble del Mínimo, y nunca menos de 1.
Decimal cantidadSugerida(Decimal hay, Decimal? minimo) {
  final falta = (minimo ?? Decimal.zero) * Decimal.fromInt(2) - hay;
  return falta < Decimal.one ? Decimal.one : falta;
}

/// Una cosa de la lista ya calculada, lista para mostrarse.
class CosaPorComprar {
  const CosaPorComprar({
    required this.cosa,
    required this.nombre,
    required this.cantidad,
    required this.estado,
    required this.precioDeVenta,
    this.proveedorId,
    this.precio,
    this.precioAnterior,
    this.codigo,
    this.referencia,
    this.confirmado,
    this.agregada = false,
    this.porSubir = false,
    this.encargo,
    this.linea,
  });

  final Cosa cosa;
  final String nombre;
  final Decimal cantidad;
  final EstadoEnLista estado;

  /// Nulo: sin Proveedor.
  final String? proveedorId;

  /// Lo que se pagó por cada uno, si se escribió.
  final Decimal? precio;

  /// El confirmado en ese Proveedor; si no hay, el último en él o el costo estimado del Encargo.
  final Decimal? precioAnterior;

  /// El de [proveedorId], si tiene y lo puede ver este Usuario.
  final String? codigo;

  /// De dónde sale [precioAnterior]; nulo si no hay.
  final Referencia? referencia;

  /// Si [referencia] es ese, para decir de cuándo es.
  final PrecioConfirmado? confirmado;

  /// Por cada uno: el precio al Cliente o, si es para la tienda, el de venta.
  final Decimal precioDeVenta;

  /// Para la tienda, agregada a mano.
  final bool agregada;

  /// Tiene un cambio que solo está en este dispositivo.
  final bool porSubir;

  /// Los dos son nulos si es para la tienda.
  final Encargo? encargo;
  final LineaDeEncargo? linea;

  bool get comprada => estado == EstadoEnLista.comprado;

  /// De quién son sus códigos: del Producto o, si no lo es, de la línea de su Encargo.
  Cosa get conCodigos => switch (linea?.productoId) {
    final productoId? => cosaDeLaTienda(productoId),
    null => cosa,
  };

  /// Falso también si su Encargo se canceló: ahora es para la tienda.
  bool get delCliente =>
      linea != null && linea!.estado != EstadoDeLinea.cancelado;

  Revision get revision => Revision(
    cantidad: cantidad,
    precioDeVenta: precioDeVenta,
    pagado: comprada ? precio : null,
    anterior: precioAnterior,
  );

  /// Ya está en la tienda o se entregó: no se quita de comprado.
  bool get yaLlego => switch (linea?.estado) {
    EstadoDeLinea.tienda || EstadoDeLinea.entregado => true,
    _ => false,
  };
}

/// La parte de la API de la Lista de compras. Solo el Dueño.
abstract interface class ApiDeLista {
  Future<DatosDeLista> listaDeCompras(Usuario usuario);

  /// Lo nuevo, con conexión. Devuelve cómo quedó la cosa. Repetir el [id] no hace nada.
  Future<LineaDelViaje> cambiarLista(
    Usuario usuario,
    String id,
    CambioDeLista cambio,
  );

  /// Nulo lo quita.
  Future<void> ponerMinimo(Usuario usuario, String productoId, Decimal? minimo);
}

/// La parte de [ApiDeLista] de ApiHttp.
mixin ApiDeListaHttp implements ApiDeLista {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<DatosDeLista> listaDeCompras(Usuario usuario) async =>
      DatosDeLista.deJson(
        await delNegocio(usuario, 'GET', 'lista-de-compras')
            as Map<String, dynamic>,
      );

  @override
  Future<LineaDelViaje> cambiarLista(
    Usuario usuario,
    String id,
    CambioDeLista cambio,
  ) async => LineaDelViaje.deJson(
    await delNegocio(
      usuario,
      'PUT',
      'lista-de-compras/cambios/$id',
      cambio.aJson(),
    ) as Map<String, dynamic>,
  );

  @override
  Future<void> ponerMinimo(
    Usuario usuario,
    String productoId,
    Decimal? minimo,
  ) => delNegocio(usuario, 'PUT', 'productos/$productoId/minimo', {
    'minimo': minimo?.toString(),
  });
}

Decimal? _decimal(Object? texto) =>
    texto == null ? null : Decimal.parse(texto as String);

DateTime? _momento(Object? texto) =>
    texto == null ? null : DateTime.parse(texto as String);

T? _objeto<T>(Object? json, T Function(Map<String, dynamic>) leer) =>
    json == null ? null : leer(json as Map<String, dynamic>);

List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
  for (final e in json as List) leer(e as Map<String, dynamic>),
];

Map<String, Decimal> _cantidades(Object? json) => {
  for (final MapEntry(:key, :value) in (json as Map<String, dynamic>).entries)
    key: Decimal.parse(value as String),
};
