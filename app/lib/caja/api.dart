import 'dart:typed_data';

import 'package:decimal/decimal.dart';

import 'anticipo.dart';
import 'api_inventario.dart';
import 'api_ventas.dart';
import 'cancelaciones.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';
import 'dinero_del_viaje.dart';
import 'encargo.dart';
import 'lista_de_compras.dart';
import 'precio_confirmado.dart';
import 'viaje.dart';

enum Rol { dueno, cajero }

/// Función opcional: parte del sistema que el Dueño enciende o apaga.
enum Funcion { encargos, compras, codigosDelProveedor }

class Usuario {
  const Usuario({
    required this.negocioId,
    required this.id,
    required this.nombre,
    required this.rol,
  });

  factory Usuario.deJson(Map<String, dynamic> json) => Usuario(
    negocioId: json['negocioId'] as String,
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    rol: Rol.values.byName(json['rol'] as String),
  );

  final String negocioId;
  final String id;
  final String nombre;
  final Rol rol;

  bool get esDueno => rol == Rol.dueno;

  Map<String, dynamic> aJson() => {
    'negocioId': negocioId,
    'id': id,
    'nombre': nombre,
    'rol': rol.name,
  };

  @override
  bool operator ==(Object other) => other is Usuario && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Lo que baja a cada Caja.
class Configuracion {
  const Configuracion({
    required this.negocio,
    required this.funciones,
    this.conComprobante = const {},
    this.limiteBloquea = false,
  });

  factory Configuracion.deJson(Map<String, dynamic> json) => Configuracion(
    negocio: json['negocio'] as String,
    funciones: {
      for (final f in json['funciones'] as List)
        Funcion.values.byName(f as String),
    },
    conComprobante: {
      for (final m in json['conComprobante'] as List? ?? [])
        MetodoDePago.values.byName(m as String),
    },
    limiteBloquea: json['limiteBloquea'] as bool? ?? false,
  );

  final String negocio;

  /// Las encendidas.
  final Set<Funcion> funciones;

  /// Los métodos para los que el Dueño pide Comprobante de pago.
  final Set<MetodoDePago> conComprobante;

  /// Con conexión no se puede pasar del Límite de Fiado; en falso, solo se avisa.
  final bool limiteBloquea;

  Configuracion con({
    Set<Funcion>? funciones,
    Set<MetodoDePago>? conComprobante,
    bool? limiteBloquea,
  }) => Configuracion(
    negocio: negocio,
    funciones: funciones ?? this.funciones,
    conComprobante: conComprobante ?? this.conComprobante,
    limiteBloquea: limiteBloquea ?? this.limiteBloquea,
  );

  Map<String, dynamic> aJson() => {
    'negocio': negocio,
    'funciones': [for (final f in funciones) f.name],
    'conComprobante': [for (final m in conComprobante) m.name],
    'limiteBloquea': limiteBloquea,
  };
}

/// Algo que el Negocio vende.
class Producto {
  const Producto({
    required this.id,
    required this.nombre,
    required this.precio,
    this.porCompletar = false,
  });

  factory Producto.deJson(Map<String, dynamic> json) => Producto(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    precio: Decimal.parse(json['precio'] as String),
    porCompletar: json['porCompletar'] as bool? ?? false,
  );

  final String id;
  final String nombre;
  final Decimal precio;

  /// Se creó solo con lo indispensable: el Dueño todavía no revisa sus datos.
  final bool porCompletar;

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'precio': '$precio',
    'porCompletar': porCompletar,
  };
}

/// Lo que impide apagar una Función. La pantalla lo traduce por su código.
class Motivo {
  const Motivo(this.codigo, this.cantidad);

  final String codigo;
  final int cantidad;
}

class EstadoFuncion {
  const EstadoFuncion({
    required this.funcion,
    required this.encendida,
    this.motivo,
  });

  factory EstadoFuncion.deJson(Map<String, dynamic> json) => EstadoFuncion(
    funcion: Funcion.values.byName(json['funcion'] as String),
    encendida: json['encendida'] as bool,
    motivo: switch (json['motivo']) {
      {'codigo': final String codigo, 'cantidad': final int cantidad} => Motivo(
        codigo,
        cantidad,
      ),
      _ => null,
    },
  );

  final Funcion funcion;
  final bool encendida;
  final Motivo? motivo;
}

/// La API propia (ADR 0002), lo único con lo que habla la app.
/// Todo puede lanzar [SinConexion] o [Rechazo].
abstract interface class Api
    implements
        ApiInventario,
        ApiDeLista,
        ApiDeViaje,
        ApiDeDinero,
        ApiDeCodigos,
        ApiDeConfirmados,
        ApiDeVentas,
        ApiDeCancelaciones {
  /// Solo desarrollo, mientras no haya inicio de sesión.
  Future<List<Usuario>> usuarios();
  Future<Configuracion> configuracion(Usuario usuario);

  /// Por nombre.
  Future<List<Producto>> productos(Usuario usuario);

  /// Por nombre.
  Future<List<Cliente>> clientes(Usuario usuario);

  /// Devuelve otro Cliente si ya tenía ese teléfono y no se dijo [aunqueSeRepita].
  Future<Cliente> registrarCliente(
    Usuario usuario,
    Cliente cliente,
    bool aunqueSeRepita,
  );

  /// Del más nuevo al más viejo. Al Cajero le llegan sin costo estimado.
  Future<List<Encargo>> encargos(Usuario usuario);

  /// Lo nuevo, con conexión: se rechaza si la Función está apagada.
  Future<Encargo> anotarEncargo(Usuario usuario, Encargo encargo);

  /// Solo el Dueño. Se rechaza si el precio ya no es [antes], el que se veía al decidir.
  Future<Encargo> cambiarPrecio(
    Usuario usuario,
    String encargoId,
    String lineaId,
    Decimal precio,
    Decimal antes,
  );

  /// La línea queda en la tienda, apartada para su Cliente. Repetirlo no cambia nada.
  Future<Encargo> marcarLlego(
    Usuario usuario,
    String encargoId,
    String lineaId,
  );

  /// Repetir el id no cambia nada.
  Future<void> subirFoto(Usuario usuario, String id, Uint8List foto);
  Future<Uint8List> foto(Usuario usuario, String id);

  /// Solo el Dueño.
  Future<Decimal> porcentajeSugerido(Usuario usuario);

  /// Solo el Dueño.
  Future<void> cambiarPorcentaje(Usuario usuario, Decimal porcentaje);

  /// Solo el Dueño. Este dispositivo como Caja, con su serie; repetir el [id] da la misma.
  Future<CajaRegistrada> registrarCaja(Usuario usuario, String id);

  /// Solo el Dueño. Devuelve todos los que lo piden.
  Future<Set<MetodoDePago>> pedirComprobante(
    Usuario usuario,
    MetodoDePago metodo,
    bool pedir,
  );

  /// Con conexión: se rechaza si pasa de lo que falta. Devuelve cómo quedó el Encargo.
  Future<Encargo> recibirAnticipo(OperacionPendiente anticipo);

  /// Lo que quedó pendiente sin conexión, a nombre de quien lo hizo.
  /// Devuelve por qué no se aceptó, o nulo.
  Future<String?> subirOperacion(OperacionPendiente operacion);

  /// Solo el Dueño.
  Future<List<EstadoFuncion>> funciones(Usuario usuario);

  /// Solo el Dueño. Devuelve cómo quedaron todas.
  Future<List<EstadoFuncion>> cambiarFuncion(
    Usuario usuario,
    Funcion funcion,
    bool encendida,
  );
}

/// El servidor no contestó.
class SinConexion implements Exception {
  const SinConexion();
}

/// El servidor contestó que falló con este pedido. Lo demás puede funcionar: la cola sigue con lo que
/// viene detrás. Para el resto de la app es como no tener conexión.
class FallaDelServidor extends SinConexion {
  const FallaDelServidor();
}

/// El servidor dijo que no; la pantalla traduce el código.
class Rechazo implements Exception {
  const Rechazo(this.codigo);

  final String codigo;

  @override
  String toString() => 'Rechazo: $codigo';
}
