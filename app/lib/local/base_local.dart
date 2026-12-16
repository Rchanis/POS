/// Un documento guardado en la base local: un mapa que se puede pasar a JSON.
typedef Documento = Map<String, Object?>;

/// Una escritura dentro de [BaseLocal.escribir].
sealed class Escritura {
  const Escritura(this.coleccion, this.id);
  final String coleccion;
  final String id;
}

class Guardar extends Escritura {
  const Guardar(super.coleccion, super.id, this.documento);
  final Documento documento;
}

class Borrar extends Escritura {
  const Borrar(super.coleccion, super.id);
}

/// La base local de la Caja, detrás de su propia interfaz (ADR 0002).
///
/// Guarda documentos por colección. Es copia de lo que baja del servidor (catálogo, configuración)
/// y cola de lo hecho en la Caja. [todos] devuelve los documentos en el orden en que se crearon.
abstract interface class BaseLocal {
  Future<Documento?> leer(String coleccion, String id);

  Future<List<Documento>> todos(String coleccion);

  /// Aplica todas las escrituras juntas: o quedan todas o ninguna.
  Future<void> escribir(List<Escritura> escrituras);

  /// Borra todos los datos de la Caja (cerrar sesión, Dar de baja).
  Future<void> borrarTodo();
}

extension AtajosBaseLocal on BaseLocal {
  Future<void> guardar(String coleccion, String id, Documento documento) =>
      escribir([Guardar(coleccion, id, documento)]);

  Future<void> borrar(String coleccion, String id) => escribir([Borrar(coleccion, id)]);
}
