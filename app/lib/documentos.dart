import 'package:decimal/decimal.dart';

import 'caja/anticipo.dart';
import 'caja/encargo.dart';
import 'caja/venta.dart';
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

/// El Ticket de una entrega. Las cifras son las de la Venta, aunque el precio del Encargo haya cambiado después.
Documento documentoDeVenta(
  Textos textos, {
  required String negocio,
  required String cliente,
  required Venta venta,
}) => Documento(
  negocio: negocio,
  titulo: textos.ticketNumero(venta.numero),
  cosas: [
    for (final l in venta.lineas)
      '${cantidad(l.cantidad)} × ${l.descripcion} · ${quetzales(l.total)}',
  ],
  datos: [
    (textos.fecha, fechaHora(venta.vendidaEn)),
    (textos.documentoCliente, cliente),
    (textos.documentoAtendio, venta.usuario),
    (textos.total, quetzales(venta.total)),
    for (final p in venta.pagos) ...[
      (nombreDeForma(textos, p.forma), quetzales(p.monto)),
      if (p.referencia case final referencia?) (textos.referencia, referencia),
      if (p.recibido case final recibido?) ...[
        (textos.recibido, quetzales(recibido)),
        (textos.vuelto, quetzales(recibido - p.monto)),
      ],
    ],
    if (venta.saldoNuevo case final saldo?)
      (textos.saldoNuevo, quetzales(saldo)),
  ],
  leyenda: textos.noEsFactura,
);

String nombreDeForma(Textos textos, FormaDePago forma) => switch (forma) {
  FormaDePago.anticipo => textos.anticipo,
  FormaDePago.fiado => textos.fiado,
  _ => nombreDelMetodo(textos, forma.metodo!),
};

String nombreDelMetodo(Textos textos, MetodoDePago metodo) => switch (metodo) {
  MetodoDePago.efectivo => textos.efectivo,
  MetodoDePago.tarjeta => textos.tarjeta,
  MetodoDePago.transferencia => textos.transferencia,
  MetodoDePago.saldoAFavor => textos.saldoAFavor,
};
