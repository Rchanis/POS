import 'package:flutter/foundation.dart';

import 'anticipo.dart';
import 'api.dart';
import 'base_local.dart';
import 'cancelaciones.dart';
import 'codigos_del_proveedor.dart';
import 'cola.dart';
import 'compras_de_caja.dart';
import 'encargos_de_caja.dart';
import 'entregas.dart';
import 'inventario.dart';
import 'lista_de_compras.dart';
import 'precio_confirmado.dart';
import 'turnos.dart';
import 'viaje.dart';

/// Motor de la Caja: lo que pasa en el dispositivo, debajo de la pantalla.
/// Avisa a las pantallas cuando algo cambia.
class Caja extends ChangeNotifier {
  Caja({required this._api, required this._base});

  final Api _api;
  final BaseLocal _base;

  /// Clientes y Encargos.
  late final encargos = EncargosDeCaja(this, _api, _base, _cambio);

  /// La serie de esta Caja, su Turno, los Anticipos y el Corte.
  late final turnos = TurnosDeCaja(this, _api, _base, _cambio);

  /// Entregar y cobrar Encargos, y el Fiado.
  late final entregas = EntregasDeCaja(this, _api, _cambio);

  /// Cancelar Encargos y usar el Saldo a favor.
  late final cancelaciones = CancelacionesDeCaja(this, _api, _base);

  /// Lo hecho aquí que falta por subir.
  late final cola = ColaDeCaja(this, _api, _base, _cambio);

  /// La Lista de compras.
  late final compras = ComprasDeCaja(this, _api, _base, _cambio);

  /// Recibir el Viaje.
  late final viaje = ViajeDeCaja(this, _api);

  /// Los Códigos del proveedor.
  late final codigos = CodigosDeCaja(this);

  /// Los precios que alguien vio con un Proveedor, sin comprar.
  late final confirmados = ConfirmadosDeCaja(this);

  void _cambio() {
    _bajada++;
    notifyListeners();
  }

  /// Entradas, Existencias y Proveedores.
  late final inventario = Inventario(_api, this);

  Usuario? _usuario;
  Configuracion? _configuracion;
  List<Producto> _productos = [];
  bool _sinConexion = false;
  int _bajada = 0;
  int _entrada = 0;

  Usuario? get usuario => _usuario;

  /// Cambia cada vez que alguien entra, aunque sea la misma persona.
  int get entrada => _entrada;
  Configuracion? get configuracion => _configuracion;

  /// El catálogo, por nombre; sin conexión, el último que bajó.
  List<Producto> get productos => _productos;

  /// La última bajada no pudo llegar al servidor.
  bool get sinConexion => _sinConexion;

  /// Toda pantalla, menú o aviso de una Función pregunta aquí antes de mostrarse.
  bool encendida(Funcion funcion) =>
      _configuracion?.funciones.contains(funcion) ?? false;

  /// Con quién se puede entrar; sin conexión, los últimos que bajaron.
  Future<List<Usuario>> usuarios() async {
    try {
      final usuarios = await _api.usuarios();
      _base.guardarUsuarios(usuarios);
      return usuarios;
    } on SinConexion {
      final guardados = _base.usuarios();
      if (guardados.isEmpty) rethrow;
      return guardados;
    }
  }

  /// La primera vez en este dispositivo pide conexión; después entra con lo guardado.
  Future<void> entrar(Usuario usuario) async {
    final entrada = ++_entrada;
    final guardada = _base.configuracion(usuario.negocioId);
    final (configuracion, productos) = guardada != null
        ? (guardada, _base.productos(usuario.negocioId))
        : await _bajar(usuario);
    final deEncargos = guardada == null ? await encargos.bajar(usuario) : null;
    final deCompras = guardada == null
        ? await compras.bajar(usuario, configuracion)
        : null;
    if (entrada != _entrada) return; // ya se tocó a otro
    _usuario = usuario;
    cancelaciones.abrir();
    cola.leer();
    deEncargos == null ? encargos.abrir() : encargos.poner(deEncargos);
    deCompras == null ? compras.abrir() : compras.poner(deCompras);
    _poner(configuracion, productos);
    if (guardada != null) await sincronizar();
  }

  void salir() {
    _bajada++;
    _usuario = null;
    _configuracion = null;
    _productos = [];
    cola.leer();
    encargos.cerrar();
    compras.cerrar();
    inventario.borrador = null;
    notifyListeners();
  }

  Future<(Configuracion, List<Producto>)> _bajar(Usuario usuario) async =>
      (await _api.configuracion(usuario), await _api.productos(usuario));

  /// Sube lo pendiente y baja la configuración, el catálogo, los Encargos y la Lista de compras.
  /// Sin conexión sigue con lo que hay.
  Future<void> sincronizar() async {
    final usuario = _usuario;
    if (usuario == null) return;
    if (cola.hayPorSubir) {
      try {
        await cola.subir();
      } on SinConexion {
        if (_usuario != usuario) return;
        _sinConexion = true;
        notifyListeners();
        return;
      }
      if (_usuario != usuario) return;
    }
    final bajada = ++_bajada;
    (Configuracion, List<Producto>)? nueva;
    DatosDeEncargos? deEncargos;
    DatosDeLista? deCompras;
    var completa = false;
    try {
      nueva = await _bajar(usuario);
      deEncargos = await encargos.bajar(usuario);
      deCompras = await compras.bajar(usuario, nueva.$1);
      completa = true;
    } on SinConexion {
      // Sigue con la guardada.
    } on Rechazo {
      if (bajada == _bajada) salir(); // el servidor ya no lo reconoce
      return;
    }
    if (bajada != _bajada) return; // ya hay otra más nueva, o salió
    _sinConexion = !completa;
    if (deEncargos != null) encargos.poner(deEncargos);
    if (deCompras != null) compras.poner(deCompras);
    nueva == null ? notifyListeners() : _poner(nueva.$1, nueva.$2);
  }

  void _poner(Configuracion configuracion, [List<Producto>? productos]) {
    _bajada++; // lo que venga en camino ya es viejo
    _configuracion = configuracion;
    _base.guardarConfiguracion(_usuario!.negocioId, configuracion);
    if (productos != null) {
      _productos = productos;
      _base.guardarProductos(_usuario!.negocioId, productos);
    }
    notifyListeners();
  }

  /// Pide conexión.
  Future<List<EstadoFuncion>> funciones() => _api.funciones(_usuario!);

  /// Pide conexión.
  Future<List<EstadoFuncion>> cambiarFuncion(
    Funcion funcion,
    bool encendida,
  ) async {
    final usuario = _usuario!;
    final teniaCodigos = codigos.seVen;
    final estados = await _api.cambiarFuncion(usuario, funcion, encendida);
    if (_usuario != usuario) return estados;
    _poner(
      _configuracion!.con(
        funciones: {
          for (final e in estados)
            if (e.encendida) e.funcion,
        },
      ),
    );
    // Mientras estaba apagada bajó todo sin códigos.
    if (!teniaCodigos && codigos.seVen) sincronizar().ignore();
    return estados;
  }

  /// Solo el Dueño. Pide conexión.
  Future<void> pedirComprobante(MetodoDePago metodo, bool pedir) async {
    final usuario = _usuario!;
    final metodos = await _api.pedirComprobante(usuario, metodo, pedir);
    if (_usuario != usuario) return;
    _poner(_configuracion!.con(conComprobante: metodos));
  }

  /// Solo el Dueño. Pide conexión.
  Future<void> cambiarLimiteBloquea(bool bloquea) async {
    final usuario = _usuario!;
    await _api.cambiarLimiteBloquea(usuario, bloquea);
    if (_usuario != usuario) return;
    _poner(_configuracion!.con(limiteBloquea: bloquea));
  }
}
