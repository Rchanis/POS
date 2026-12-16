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

  /// Como texto, para pegarlo en WhatsApp.
  static Future<void> comoTexto(Documento documento) =>
      SharePlus.instance.share(ShareParams(text: documento.comoTexto(), title: documento.titulo));
}
