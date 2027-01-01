import 'package:decimal/decimal.dart';

import 'api.dart';
import 'api_inventario.dart';

/// La parte de [ApiInventario] de ApiHttp.
mixin ApiInventarioHttp implements ApiInventario {
  Future<Object?> delNegocio(
    Usuario usuario,
    String metodo,
    String ruta, [
    Object? cuerpo,
  ]);

  @override
  Future<List<Entrada>> entradas(Usuario usuario) async =>
      _lista(await delNegocio(usuario, 'GET', 'entradas'), Entrada.deJson);

  @override
  Future<Entrada> registrarEntrada(
    Usuario usuario,
    Entrada entrada, {
    String? proveedorId,
  }) async => Entrada.deJson(
    await delNegocio(usuario, 'POST', 'entradas', {
      'id': entrada.id,
      'fecha': entrada.fecha.toIso8601String().substring(0, 10),
      'deQuien': entrada.deQuien,
      'nota': entrada.nota,
      'proveedorId': proveedorId,
      'lineas': [for (final l in entrada.lineas) l.aJson()],
    }) as Map<String, dynamic>,
  );

  @override
  Future<List<SinCosto>> sinCosto(Usuario usuario) async => _lista(
    await delNegocio(usuario, 'GET', 'entradas/sin-costo'),
    SinCosto.deJson,
  );

  @override
  Future<void> completarCosto(Usuario usuario, SinCosto linea, Decimal costo) =>
      delNegocio(
        usuario,
        'PUT',
        linea.entradaId == null
            ? 'encargos/${linea.encargoId}/lineas/${linea.lineaId}/costo'
            : 'entradas/${linea.entradaId}/lineas/${linea.numero}/costo',
        {'costo': '$costo'},
      );

  @override
  Future<List<Existencias>> existencias(Usuario usuario) async => _lista(
    await delNegocio(usuario, 'GET', 'existencias'),
    Existencias.deJson,
  );

  @override
  Future<List<Proveedor>> proveedores(Usuario usuario) async =>
      _lista(await delNegocio(usuario, 'GET', 'proveedores'), Proveedor.deJson);

  @override
  Future<List<Proveedor>> guardarProveedor(
    Usuario usuario,
    Proveedor proveedor,
  ) async => _lista(
    await delNegocio(usuario, 'PUT', 'proveedores/${proveedor.id}', {
      'nombre': proveedor.nombre,
      'telefono': proveedor.telefono,
      'nota': proveedor.nota,
      'busqueda': proveedor.busqueda,
    }),
    Proveedor.deJson,
  );

  @override
  Future<List<ProveedorDeProducto>> proveedoresDeProductos(
    Usuario usuario,
  ) async => _lista(
    await delNegocio(usuario, 'GET', 'productos/proveedores'),
    ProveedorDeProducto.deJson,
  );

  @override
  Future<List<ProveedorDeProducto>> agregarProveedorDeProducto(
    Usuario usuario,
    String productoId,
    String proveedorId,
  ) async => _lista(
    await delNegocio(
      usuario,
      'PUT',
      'productos/$productoId/proveedores/$proveedorId',
    ),
    ProveedorDeProducto.deJson,
  );

  @override
  Future<List<ProveedorDeProducto>> ponerProveedorHabitual(
    Usuario usuario,
    String productoId,
    String proveedorId,
  ) async => _lista(
    await delNegocio(
      usuario,
      'PUT',
      'productos/$productoId/proveedor-habitual',
      {'proveedorId': proveedorId},
    ),
    ProveedorDeProducto.deJson,
  );

  List<T> _lista<T>(Object? json, T Function(Map<String, dynamic>) leer) => [
    for (final e in json as List) leer(e as Map<String, dynamic>),
  ];
}
