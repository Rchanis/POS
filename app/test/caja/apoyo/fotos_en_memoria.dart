import 'dart:typed_data';

import 'package:pos/caja/fotos.dart';

/// Fotos de Comprobante en memoria, que se pueden "perder" para probar el Comprobante pendiente.
class FotosEnMemoria implements AlmacenFotos {
  final _fotos = <String, Uint8List>{};

  @override
  Future<String> guardar(Uint8List bytes) async {
    final ruta = 'foto-${_fotos.length + 1}';
    _fotos[ruta] = bytes;
    return ruta;
  }

  @override
  Future<Uint8List?> leer(String ruta) async => _fotos[ruta];

  void perder(String ruta) => _fotos.remove(ruta);
}
