import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../formato.dart';
import 'api.dart';
import 'api_inventario.dart';
import 'caja.dart';
import 'id.dart';

/// Lo que se sabe de los Proveedores de un Negocio.
class DatosDeCompras {
  const DatosDeCompras(this.proveedores, this.deProductos);

  /// Por nombre.
  final List<Proveedor> proveedores;
  final List<ProveedorDeProducto> deProductos;

  Proveedor proveedor(String id) => proveedores.firstWhere((p) => p.id == id);

  /// El habitual primero y los demás por nombre.
  List<ProveedorDeProducto> deProducto(String productoId) {
    final suyos = {
      for (final p in deProductos)
        if (p.productoId == productoId) p.proveedorId: p,
    };
    final porNombre = [for (final p in proveedores) ?suyos[p.id]];
    return [
      ...porNombre.where((p) => p.habitual),
      ...porNombre.where((p) => !p.habitual),
    ];
  }
}

class DatosDeEntradas {
  const DatosDeEntradas(
    this.entradas,
    this.existencias,
    this.compras,
    this.sinCosto,
  );

  /// Las más nuevas primero.
  final List<Entrada> entradas;

  /// Por id de Producto.
  final Map<String, Existencias> existencias;

  /// Nulo con Compras apagada.
  final DatosDeCompras? compras;

  /// Lo que llegó en un Viaje y todavía no tiene costo.
  final List<SinCosto> sinCosto;
}

/// Una línea mientras se escribe.
class LineaDeBorrador {
  LineaDeBorrador(this.producto);

  final Producto producto;
  String cantidad = '';
  String costo = '';

  LineaDeEntrada? get linea {
    final (cantidad, costo) = (
      leerNumero(this.cantidad, decimales: 3),
      leerNumero(this.costo),
    );
    return cantidad == null || costo == null
        ? null
        : LineaDeEntrada(
            productoId: producto.id,
            cantidad: cantidad,
            costo: costo,
          );
  }
}

/// Una Entrada mientras se escribe. Conserva su id, para que reintentar no la duplique.
class BorradorDeEntrada {
  final String id = nuevoId();
  DateTime fecha = DateTime.now();

  /// Cuenta con Compras encendida.
  String? proveedorId;

  /// Cuenta con Compras apagada.
  String deQuien = '';
  String nota = '';
  final List<LineaDeBorrador> lineas = [];

  bool get completo =>
      lineas.isNotEmpty && lineas.every((l) => l.linea != null);

  Decimal get total =>
      lineas.fold(Decimal.zero, (t, l) => t + (l.linea?.total ?? Decimal.zero));
}

/// Entradas, Existencias y Proveedores. Todo pide conexión y es solo del Dueño; nada queda en el dispositivo.
/// Avisa cuando empieza y termina de guardar una Entrada.
class Inventario extends ChangeNotifier {
  Inventario(this._api, this._caja);

  final Api _api;
  final Caja _caja;

  /// La Entrada a medias; sigue aquí al cambiar de pantalla.
  BorradorDeEntrada? borrador;

  bool _guardando = false;

  /// El [borrador] va en camino: no se puede cambiar, aunque se salga de la pantalla y se vuelva.
  bool get guardando => _guardando;

  Usuario get _usuario => _caja.usuario!;

  Future<DatosDeEntradas> entradas() async {
    final usuario = _usuario;
    DatosDeCompras? compras;
    if (_caja.encendida(Funcion.compras)) {
      try {
        compras = await this.compras();
      } on Rechazo catch (rechazo) {
        if (rechazo.codigo != 'funcion_apagada') rethrow;
        await _caja.sincronizar(); // la apagaron en otro dispositivo
      }
    }
    return DatosDeEntradas(
      await _api.entradas(usuario),
      {for (final e in await _api.existencias(usuario)) e.productoId: e},
      compras,
      await _api.sinCosto(usuario),
    );
  }

  Future<Entrada> registrar(BorradorDeEntrada borrador) async {
    final conCompras = _caja.encendida(Funcion.compras);
    _guardando = true;
    notifyListeners();
    try {
      final guardada = await _api.registrarEntrada(
        _usuario,
        Entrada(
          id: borrador.id,
          fecha: borrador.fecha,
          deQuien: conCompras ? '' : borrador.deQuien,
          nota: borrador.nota,
          lineas: [for (final l in borrador.lineas) l.linea!],
        ),
        proveedorId: conCompras ? borrador.proveedorId : null,
      );
      if (this.borrador == borrador) this.borrador = null;
      // La lista muestra con qué precio se compara.
      if (conCompras) _caja.sincronizar().ignore();
      return guardada;
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }

  /// Escribe lo que costó algo que ya había llegado.
  Future<void> completarCosto(SinCosto linea, Decimal costo) async {
    await _api.completarCosto(_usuario, linea, costo);
    _caja.sincronizar().ignore(); // el Encargo y la lista muestran precios
  }

  Future<DatosDeCompras> compras() async {
    final usuario = _usuario;
    // En este orden: lo que se agregue entre las dos no nombra a un Proveedor que falte.
    final deProductos = await _api.proveedoresDeProductos(usuario);
    return DatosDeCompras(await _api.proveedores(usuario), deProductos);
  }

  Future<DatosDeCompras> guardarProveedor(
    DatosDeCompras datos,
    Proveedor proveedor,
  ) async {
    final proveedores = await _api.guardarProveedor(_usuario, proveedor);
    _caja.sincronizar().ignore(); // la lista tiene su nombre y su búsqueda
    return DatosDeCompras(proveedores, datos.deProductos);
  }

  Future<DatosDeCompras> agregarProveedor(
    DatosDeCompras datos,
    String productoId,
    String proveedorId,
  ) async => DatosDeCompras(
    datos.proveedores,
    await _api.agregarProveedorDeProducto(_usuario, productoId, proveedorId),
  );

  Future<DatosDeCompras> ponerHabitual(
    DatosDeCompras datos,
    String productoId,
    String proveedorId,
  ) async => DatosDeCompras(
    datos.proveedores,
    await _api.ponerProveedorHabitual(_usuario, productoId, proveedorId),
  );
}
