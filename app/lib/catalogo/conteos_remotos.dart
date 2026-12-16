import '../api/api_pos.dart';
import '../dominio/medidas.dart';

/// Cómo se eligen los Productos de un Conteo.
sealed class SeleccionDeConteo {
  const SeleccionDeConteo();

  Map<String, Object?> aJson();
}

class ContarTodos extends SeleccionDeConteo {
  const ContarTodos();
  @override
  Map<String, Object?> aJson() => {'todos': true};
}

class ContarExistenciasBajas extends SeleccionDeConteo {
  const ContarExistenciasBajas();
  @override
  Map<String, Object?> aJson() => {'existenciasBajas': true};
}

class ContarCategoria extends SeleccionDeConteo {
  const ContarCategoria(this.categoriaId);
  final String categoriaId;
  @override
  Map<String, Object?> aJson() => {'categoriaId': categoriaId};
}

/// Productos elegidos a mano o escaneando.
class ContarProductos extends SeleccionDeConteo {
  const ContarProductos(this.productoIds);
  final List<String> productoIds;
  @override
  Map<String, Object?> aJson() => {'productoIds': productoIds};
}

class LineaDeConteo {
  const LineaDeConteo(this._json);

  final Map<String, Object?> _json;

  String get productoId => _json['productoId'] as String;
  String get nombre => _json['nombre'] as String;
  String get unidad => _json['unidad'] as String;

  /// Solo el Dueño las ve: el Cajero cuenta a ciegas.
  Cantidad? get existencias => _cantidad('existencias');
  Cantidad? get contado => _cantidad('contado');
  Cantidad? get diferencia => _cantidad('diferencia');
  bool get enRevision => _json['enRevision'] as bool? ?? false;
  bool get aplicada => _json['aplicada'] as bool? ?? false;

  Cantidad? _cantidad(String campo) => _json[campo] == null ? null : Cantidad.deNumero(_json[campo] as num);
}

class Conteo {
  const Conteo(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id'] as String;
  String get estado => _json['estado'] as String;
  DateTime get creadoEn => DateTime.parse(_json['creadoEn'] as String);
  List<LineaDeConteo> get lineas =>
      [for (final l in (_json['lineas'] as List<Object?>).cast<Map<String, Object?>>()) LineaDeConteo(l)];
}

/// Conteos de inventario. Todo pide conexión.
class ConteosRemotos {
  const ConteosRemotos(this.api);

  final ApiPos api;

  Future<Conteo> crear(SeleccionDeConteo seleccion) async => Conteo(await api.post('/conteos', seleccion.aJson()) as Map<String, Object?>);

  Future<List<Conteo>> abiertos() async => [for (final c in await api.get('/conteos') as List<Object?>) Conteo(c as Map<String, Object?>)];

  Future<Conteo> obtener(String id) async => Conteo(await api.get('/conteos/$id') as Map<String, Object?>);

  Future<void> contar(String conteoId, String productoId, Cantidad contado) =>
      api.put('/conteos/$conteoId/lineas/$productoId', {'contado': contado.valor});

  Future<void> mandarARevisar(String conteoId, [List<String>? productoIds]) =>
      api.post('/conteos/$conteoId/revisar', {'productoIds': ?productoIds});

  Future<Conteo> aplicar(String conteoId, [List<String>? productoIds]) async =>
      Conteo(await api.post('/conteos/$conteoId/aplicar', {'productoIds': ?productoIds}) as Map<String, Object?>);
}
