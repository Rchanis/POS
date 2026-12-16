import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'documento.dart';
import 'pdf.dart';

/// Comparte un documento desde la Caja, también sin conexión (la app de WhatsApp lo manda cuando pueda).
abstract final class Compartir {
  static Future<void> comoPdf(Documento documento) async {
    final bytes = await documentoComoPdf(documento);
    final nombre = '${documento.titulo.replaceAll(RegExp(r'[^\w-]+'), '_')}.pdf';
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: nombre)],
      fileNameOverrides: [nombre],
      title: documento.titulo,
    ));
  }

  /// Un archivo que bajó de la API (un reporte en Excel, una exportación).
  static Future<void> archivo(List<int> bytes, String nombre, {String mime = tipoExcel}) => SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: mime, name: nombre)],
        fileNameOverrides: [nombre],
        title: nombre,
      ));

  static const tipoExcel = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  /// Texto suelto, para pegarlo en WhatsApp.
  static Future<void> texto(String texto, {String? titulo}) => SharePlus.instance.share(ShareParams(text: texto, title: titulo));

  /// Como texto, para pegarlo en WhatsApp.
  static Future<void> comoTexto(Documento documento) =>
      SharePlus.instance.share(ShareParams(text: documento.comoTexto(), title: documento.titulo));
}
