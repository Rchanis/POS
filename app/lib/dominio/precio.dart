import 'dinero.dart';
import 'medidas.dart';
import 'redondeo.dart';

/// Régimen del IVA del Negocio.
enum Regimen {
  general('General'),
  pequenoContribuyente('PequenoContribuyente');

  const Regimen(this.codigo);

  /// Como lo manda y guarda la API.
  final String codigo;

  static Regimen deCodigo(String codigo) => values.firstWhere((r) => r.codigo == codigo);
}

/// Gravable e IVA incluidos en un total.
class Desglose {
  const Desglose(this.gravable, this.iva);
  final Dinero gravable;
  final Dinero iva;
}

/// El módulo Precio e impuestos. Puro.
abstract final class Precio {
  /// Tope de Consumidor Final: desde aquí la Venta pide NIT o CUI (parámetro).
  static const topeConsumidorFinal = Dinero(250000);

  /// Total de línea con la Cantidad exacta, redondeado al centavo al final.
  static Dinero totalLinea(Cantidad cantidad, Dinero precioUnitario) =>
      Dinero(dividirRedondeando(cantidad.milesimas * precioUnitario.centavos, 1000));

  /// Precio sugerido de una Presentación: precio base × Equivalencia.
  static Dinero sugeridoPresentacion(Dinero precioBase, double equivalencia) =>
      Dinero((precioBase.centavos * equivalencia).round());

  /// El IVA siempre va incluido. En Régimen General: gravable = total / 1.12 e IVA = total − gravable.
  /// El Pequeño Contribuyente no desglosa (null).
  static Desglose? desglose(Dinero total, Regimen regimen) {
    if (regimen == Regimen.pequenoContribuyente) return null;
    final gravable = Dinero(dividirRedondeando(total.centavos * 100, 112));
    return Desglose(gravable, total - gravable);
  }

  /// Si la Venta llega al tope de Consumidor Final y debería llevar NIT o CUI. Solo avisa, no bloquea.
  static bool necesitaNitOCui(Dinero total, {Dinero tope = topeConsumidorFinal}) => total >= tope;
}
