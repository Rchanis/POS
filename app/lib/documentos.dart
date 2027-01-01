import 'package:decimal/decimal.dart';

import 'caja/anticipo.dart';
import 'caja/encargo.dart';
import 'formato.dart';
import 'textos/textos.dart';

/// Un documento no fiscal, sin decir en qué medio se muestra.
class Documento {
  const Documento({
    required this.negocio,
    required this.titulo,
    required this.cosas,
    required this.datos,
    required this.leyenda,
  });

  final String negocio;
  final String titulo;
  final List<String> cosas;

  /// Nombre y valor, en orden.
  final List<(String, String)> datos;
  final String leyenda;
}

/// Las cifras son las del momento en que se recibió, no las de hoy.
Documento documentoDeAnticipo(
  Textos textos, {
  required String negocio,
  required String cliente,
  required Encargo encargo,
  required Anticipo anticipo,
}) {
  final anteriores = anticipo.dejado - anticipo.monto;
  final falta = anticipo.total - anticipo.dejado;
  return Documento(
    negocio: negocio,
    titulo: textos.anticipoNumero(anticipo.numero),
    cosas: [
      for (final l in encargo.lineas)
        '${cantidad(l.cantidad)} × ${l.descripcion}',
    ],
    datos: [
      (textos.fecha, fechaHora(anticipo.recibidoEn)),
      (textos.documentoCliente, cliente),
      (textos.documentoRecibio, anticipo.usuario),
      (textos.documentoTotal, quetzales(anticipo.total)),
      if (anteriores > Decimal.zero)
        (textos.documentoAnteriores, quetzales(anteriores)),
      (textos.documentoEste, quetzales(anticipo.monto)),
      (textos.documentoMetodo, nombreDelMetodo(textos, anticipo.metodo)),
      if (anticipo.referencia case final referencia?)
        (textos.referencia, referencia),
      (textos.falta, quetzales(falta)),
    ],
    leyenda: textos.noEsFactura,
  );
}

String nombreDelMetodo(Textos textos, MetodoDePago metodo) => switch (metodo) {
  MetodoDePago.efectivo => textos.efectivo,
  MetodoDePago.tarjeta => textos.tarjeta,
  MetodoDePago.transferencia => textos.transferencia,
};
