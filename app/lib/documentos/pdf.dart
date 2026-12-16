import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'documento.dart';

/// El documento como PDF del ancho de un rollo de 80 mm, para compartir por WhatsApp o guardar.
Future<Uint8List> documentoComoPdf(Documento documento) async {
  final pdf = pw.Document(title: documento.titulo);
  pdf.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80,
    margin: const pw.EdgeInsets.all(8),
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [for (final r in documento.renglones) _renglon(r)],
    ),
  ));
  return pdf.save();
}

pw.Widget _renglon(Renglon renglon) {
  pw.TextStyle estilo({bool negrita = false, bool grande = false}) =>
      pw.TextStyle(fontSize: grande ? 14 : 9, fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal);
  return switch (renglon) {
    RenglonLogo() => pw.Center(child: pw.Image(pw.MemoryImage(renglon.bytes), height: 48)),
    RenglonTexto(:final texto, :final alineacion, :final negrita, :final grande) => pw.Text(
        texto,
        textAlign: alineacion == Alineacion.centro ? pw.TextAlign.center : pw.TextAlign.left,
        style: estilo(negrita: negrita, grande: grande),
      ),
    RenglonColumnas(:final izquierda, :final derecha, :final negrita) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: pw.Text(izquierda, style: estilo(negrita: negrita))),
          pw.Text(derecha, style: estilo(negrita: negrita)),
        ],
      ),
    RenglonSeparador() => pw.Divider(thickness: 0.5),
    RenglonCodigoBarras(:final valor) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 6),
        child: pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: valor, height: 36, textStyle: estilo()),
      ),
  };
}
