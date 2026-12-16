import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'base_local.dart';

/// Base local duradera en SQLite (Android y Windows).
class BaseLocalSqlite implements BaseLocal {
  BaseLocalSqlite._(this._db);

  /// Abre (o crea) la base en [ruta]. Con `:memory:` queda en memoria, útil para pruebas.
  factory BaseLocalSqlite.abrir(String ruta) {
    final db = ruta == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(ruta);
    db.execute('''
      CREATE TABLE IF NOT EXISTS documentos (
        coleccion TEXT NOT NULL,
        id TEXT NOT NULL,
        json TEXT NOT NULL,
        PRIMARY KEY (coleccion, id)
      )''');
    return BaseLocalSqlite._(db);
  }

  final Database _db;

  @override
  Future<Documento?> leer(String coleccion, String id) async {
    final filas = _db.select('SELECT json FROM documentos WHERE coleccion = ? AND id = ?', [coleccion, id]);
    return filas.isEmpty ? null : jsonDecode(filas.first['json'] as String) as Documento;
  }

  @override
  Future<List<Documento>> todos(String coleccion) async => [
        for (final fila in _db.select('SELECT json FROM documentos WHERE coleccion = ? ORDER BY rowid', [coleccion]))
          jsonDecode(fila['json'] as String) as Documento,
      ];

  @override
  Future<void> escribir(List<Escritura> escrituras) async {
    _db.execute('BEGIN');
    try {
      for (final e in escrituras) {
        switch (e) {
          case Guardar():
            _db.execute(
              'INSERT INTO documentos (coleccion, id, json) VALUES (?, ?, ?) '
              'ON CONFLICT (coleccion, id) DO UPDATE SET json = excluded.json',
              [e.coleccion, e.id, jsonEncode(e.documento)],
            );
          case Borrar():
            _db.execute('DELETE FROM documentos WHERE coleccion = ? AND id = ?', [e.coleccion, e.id]);
        }
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  Future<void> borrarTodo() async => _db.execute('DELETE FROM documentos');
}
