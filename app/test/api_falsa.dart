import 'package:decimal/decimal.dart';
import 'package:pos/caja/api.dart';

import 'api_inventario_falsa.dart';

const dueno = Usuario(negocioId: 'n1', id: 'u1', nombre: 'Ana', rol: Rol.dueno);
const cajero = Usuario(
  negocioId: 'n1',
  id: 'u2',
  nombre: 'Luis',
  rol: Rol.cajero,
);

/// La API en memoria. Con [conectada] en falso, todo falla como sin internet.
class ApiFalsa with ApiInventarioFalsa implements Api {
  @override
  bool conectada = true;
  @override
  Set<Funcion> encendidas = {};
  Map<Funcion, Motivo> motivos = {};
  List<Producto> catalogo = [
    Producto(id: 'p1', nombre: 'Arroz 10 lb', precio: Decimal.parse('58.50')),
  ];

  /// Si no es nulo, cambiar una Función o bajar la configuración se rechaza con este código.
  String? rechazo;

  /// Lo que se espera antes de contestar la configuración.
  Future<void>? demora;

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
  ) {
    _conexion();
    if (rechazo case final codigo?) throw Rechazo(codigo);
    encendida ? encendidas.add(funcion) : encendidas.remove(funcion);
    return funciones(usuario);
  }

  void _conexion() {
    if (!conectada) throw const SinConexion();
  }
}
