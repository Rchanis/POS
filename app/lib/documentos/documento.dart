import 'dart:convert';
import 'dart:typed_data';

/// Un renglón de un documento (Ticket, Ticket de Abono, de devolución, de corte), independiente del medio:
/// el mismo modelo se imprime en térmica, se comparte como PDF o como texto por WhatsApp.
sealed class Renglon {
  const Renglon();
}

class RenglonLogo extends Renglon {
  const RenglonLogo(this.base64);
  final String base64;
  Uint8List get bytes => base64Decode(base64);
}

enum Alineacion { izquierda, centro }

class RenglonTexto extends Renglon {
  const RenglonTexto(this.texto, {this.alineacion = Alineacion.centro, this.negrita = false, this.grande = false});
  final String texto;
  final Alineacion alineacion;
  final bool negrita;
  final bool grande;
}

/// Texto a la izquierda y monto a la derecha ("2 pza Refresco    Q15.00").
class RenglonColumnas extends Renglon {
  const RenglonColumnas(this.izquierda, this.derecha, {this.negrita = false});
  final String izquierda;
  final String derecha;
  final bool negrita;
}

class RenglonSeparador extends Renglon {
  const RenglonSeparador();
}

class RenglonCodigoBarras extends Renglon {
  const RenglonCodigoBarras(this.valor);
  final String valor;
}

/// Un documento no fiscal listo para cualquier medio.
class Documento {
  const Documento({required this.titulo, required this.renglones});

  /// Nombre del documento (para el archivo PDF y el mensaje de compartir).
  final String titulo;
  final List<Renglon> renglones;

  /// El documento como texto de ancho fijo (32 o 48 columnas), para WhatsApp o una térmica.
  String comoTexto({int columnas = 32}) {
    final salida = <String>[];
    for (final r in renglones) {
      switch (r) {
        case RenglonLogo():
          break;
        case RenglonTexto(:final texto, :final alineacion):
          for (final linea in _partir(texto, columnas)) {
            salida.add(alineacion == Alineacion.centro ? _centrar(linea, columnas) : linea);
          }
        case RenglonColumnas(:final izquierda, :final derecha):
          final ancho = columnas - derecha.length - 1;
          final partes = _partir(izquierda, ancho < 8 ? columnas : ancho);
          if (ancho < 8) {
            salida.addAll(partes);
            salida.add(derecha.padLeft(columnas));
          } else {
            for (var i = 0; i < partes.length - 1; i++) {
              salida.add(partes[i]);
            }
            salida.add('${partes.last.padRight(ancho)} $derecha');
          }
        case RenglonSeparador():
          salida.add('-' * columnas);
        case RenglonCodigoBarras(:final valor):
          salida.add(_centrar(valor, columnas));
      }
    }
    return salida.join('\n');
  }

  static String _centrar(String texto, int columnas) {
    final espacio = (columnas - texto.length) ~/ 2;
    return espacio <= 0 ? texto : '${' ' * espacio}$texto';
  }

  /// Parte el texto en líneas de hasta [ancho] caracteres, cortando por palabras.
  static List<String> _partir(String texto, int ancho) {
    final lineas = <String>[];
    var actual = '';
    for (var palabra in texto.split(RegExp(r'\s+')).where((p) => p.isNotEmpty)) {
      while (palabra.length > ancho) {
        if (actual.isNotEmpty) {
          lineas.add(actual);
          actual = '';
        }
        lineas.add(palabra.substring(0, ancho));
        palabra = palabra.substring(ancho);
      }
      if (actual.isEmpty) {
        actual = palabra;
      } else if (actual.length + 1 + palabra.length <= ancho) {
        actual = '$actual $palabra';
      } else {
        lineas.add(actual);
        actual = palabra;
      }
    }
    if (actual.isNotEmpty || lineas.isEmpty) lineas.add(actual);
    return lineas;
  }
}
