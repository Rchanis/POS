import 'dart:convert';

import 'base_local.dart';

/// Base local en memoria, para pruebas. Copia los documentos como lo haría una base real.
class BaseLocalEnMemoria implements BaseLocal {
  final _colecciones = <String, Map<String, String>>{};

  @override
  Future<Documento?> leer(String coleccion, String id) async {
    final texto = _colecciones[coleccion]?[id];
    return texto == null ? null : jsonDecode(texto) as Documento;
  }

  @override
  Future<List<Documento>> todos(String coleccion) async =>
      (_colecciones[coleccion]?.values ?? const <String>[]).map((t) => jsonDecode(t) as Documento).toList();

  @override
  Future<void> escribir(List<Escritura> escrituras) async {
    final textos = [for (final e in escrituras) e is Guardar ? jsonEncode(e.documento) : null];
    for (var i = 0; i < escrituras.length; i++) {
      final e = escrituras[i];
      final coleccion = _colecciones.putIfAbsent(e.coleccion, () => {});
      switch (e) {
        case Guardar():
          coleccion[e.id] = textos[i]!;
        case Borrar():
          coleccion.remove(e.id);
      }
    }
  }

  @override
  Future<void> borrarTodo() async => _colecciones.clear();
}
