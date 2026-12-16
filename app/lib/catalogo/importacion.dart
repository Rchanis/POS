import 'dart:convert';

import '../api/api_pos.dart';

/// Una fila de la planilla que no entra, con su motivo.
class FilaConError {
  const FilaConError(this.fila, this.motivo);

  final int fila;
  final String motivo;
}

/// La vista previa obligatoria antes de importar.
class VistaPreviaImportacion {
  VistaPreviaImportacion.deJson(Map<String, Object?> j)
      : filas = j['filas'] as int,
        nuevos = j['nuevos'] as int,
        yaExisten = j['yaExisten'] as int,
        productos = [
          for (final p in (j['productos'] as List<Object?>).cast<Map<String, Object?>>()) (p['nombre'] as String, p['estado'] as String),
        ],
        errores = [
          for (final e in (j['errores'] as List<Object?>).cast<Map<String, Object?>>()) FilaConError(e['fila'] as int, e['motivo'] as String),
        ],
        palabrasDesconocidas = [for (final p in j['palabrasDesconocidas'] as List<Object?>) p as String];

  final int filas;
  final int nuevos;
  final int yaExisten;

  /// Nombre y "nuevo" o "yaExiste".
  final List<(String, String)> productos;
  final List<FilaConError> errores;

  /// Unidades que no se reconocen: se pregunta una sola vez por cada una.
  final List<String> palabrasDesconocidas;
}

class ResultadoImportacion {
  ResultadoImportacion.deJson(Map<String, Object?> j)
      : creados = j['creados'] as int,
        actualizados = j['actualizados'] as int,
        sinCambios = j['sinCambios'] as int,
        saltados = j['saltados'] as int,
        conError = j['conError'] as int;

  final int creados;
  final int actualizados;
  final int sinCambios;
  final int saltados;
  final int conError;
}

/// Importar y exportar el catálogo en la API, una fila por forma de venta. Solo el Dueño, con conexión.
class ImportacionRemota {
  const ImportacionRemota(this.api);

  final ApiPos api;

  /// Para una palabra desconocida: crearla como Unidad propia.
  static const crearUnidad = '+';

  Map<String, Object?> _pedido(List<int> archivo, String nombre, Map<String, String> unidades, {bool? actualizar}) => {
        'archivo': base64Encode(archivo),
        'nombreArchivo': nombre,
        'unidades': unidades,
        if (actualizar != null) 'yaExisten': actualizar ? 'actualizar' : 'saltar',
      };

  Future<VistaPreviaImportacion> vistaPrevia(List<int> archivo, String nombre, Map<String, String> unidades) async =>
      VistaPreviaImportacion.deJson(
          await api.post('/catalogo/importar/vista-previa', _pedido(archivo, nombre, unidades)) as Map<String, Object?>);

  Future<ResultadoImportacion> importar(List<int> archivo, String nombre, Map<String, String> unidades, {required bool actualizar}) async =>
      ResultadoImportacion.deJson(
          await api.post('/catalogo/importar', _pedido(archivo, nombre, unidades, actualizar: actualizar)) as Map<String, Object?>);

  Future<List<int>> filasConError(List<int> archivo, String nombre, Map<String, String> unidades) =>
      api.descargar('/catalogo/importar/errores', cuerpo: _pedido(archivo, nombre, unidades));

  Future<List<int>> plantilla() => api.descargar('/catalogo/plantilla');

  Future<List<int>> exportar() => api.descargar('/catalogo/exportar');
}
