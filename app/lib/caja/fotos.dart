import 'dart:io';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

/// Dónde guarda la Caja las fotos de Comprobante hasta subirlas.
abstract interface class AlmacenFotos {
  /// Guarda la foto y devuelve su ruta.
  Future<String> guardar(Uint8List bytes);

  /// La foto guardada, o null si se perdió (se borró el archivo, se limpió el almacenamiento).
  Future<Uint8List?> leer(String ruta);
}

/// Fotos en archivos de la carpeta de la app.
class FotosEnArchivos implements AlmacenFotos {
  FotosEnArchivos(this.carpeta);

  final String carpeta;

  @override
  Future<String> guardar(Uint8List bytes) async {
    final archivo = File('$carpeta/comprobantes/${const Uuid().v4()}.jpg');
    await archivo.parent.create(recursive: true);
    await archivo.writeAsBytes(bytes, flush: true);
    return archivo.path;
  }

  @override
  Future<Uint8List?> leer(String ruta) async {
    final archivo = File(ruta);
    return await archivo.exists() ? archivo.readAsBytes() : null;
  }
}
