import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'api.dart';

/// Lo que la Caja guarda en el dispositivo para funcionar sin conexión (ADR 0002).
abstract interface class BaseLocal {
  List<Usuario> usuarios();
  void guardarUsuarios(List<Usuario> usuarios);

  /// La última que bajó, o nulo si nunca ha bajado.
  Configuracion? configuracion(String negocioId);
  void guardarConfiguracion(String negocioId, Configuracion configuracion);

  List<Producto> productos(String negocioId);
  void guardarProductos(String negocioId, List<Producto> productos);

  void cerrar();
}

class BaseLocalSqlite implements BaseLocal {
  BaseLocalSqlite.enArchivo(String ruta) : this._(sqlite3.open(ruta));

  BaseLocalSqlite.enMemoria() : this._(sqlite3.openInMemory());

  BaseLocalSqlite._(this._base) {
    _base.execute(
      'create table if not exists copia (clave text primary key, datos text not null)',
    );
  }

  final Database _base;

  @override
  List<Usuario> usuarios() => [
    for (final u in _leer('usuarios') as List? ?? [])
      Usuario.deJson(u as Map<String, dynamic>),
  ];

  @override
  void guardarUsuarios(List<Usuario> usuarios) =>
      _guardar('usuarios', [for (final u in usuarios) u.aJson()]);

  @override
  Configuracion? configuracion(String negocioId) =>
      switch (_leer('configuracion/$negocioId')) {
        final Map<String, dynamic> datos => Configuracion.deJson(datos),
        _ => null,
      };

  @override
  void guardarConfiguracion(String negocioId, Configuracion configuracion) =>
      _guardar('configuracion/$negocioId', configuracion.aJson());

  @override
  List<Producto> productos(String negocioId) => [
    for (final p in _leer('productos/$negocioId') as List? ?? [])
      Producto.deJson(p as Map<String, dynamic>),
  ];

  @override
  void guardarProductos(String negocioId, List<Producto> productos) =>
      _guardar('productos/$negocioId', [for (final p in productos) p.aJson()]);

  @override
  void cerrar() => _base.close();

  Object? _leer(String clave) {
    final filas = _base.select('select datos from copia where clave = ?', [
      clave,
    ]);
    return filas.isEmpty ? null : jsonDecode(filas.first['datos'] as String);
  }

  void _guardar(String clave, Object datos) => _base.execute(
    'insert into copia (clave, datos) values (?, ?) '
    'on conflict (clave) do update set datos = excluded.datos',
    [clave, jsonEncode(datos)],
  );
}
