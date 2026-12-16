import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'documento.dart';

/// Arma los documentos de la Caja a partir de lo guardado: nunca recalcula montos.
abstract final class Ticket {
  /// El Ticket de un Abono: Saldo anterior, monto y Saldo nuevo (o Saldo a favor), con su número de la serie.
  static Documento deAbono(Abono abono, ConfiguracionCaja config, Textos t) {
    final datos = config.datosFiscales;
    return Documento(
      titulo: t.abonoNumero(abono.numero),
      renglones: [
        if (datos?.logo != null) RenglonLogo(datos!.logo!),
        RenglonTexto(datos?.nombreComercial ?? config.nombreNegocio, negrita: true, grande: true),
        if (datos?.direccion != null) RenglonTexto(datos!.direccion!),
        const RenglonSeparador(),
        RenglonTexto(t.ticketDeAbono, negrita: true),
        RenglonTexto(t.abonoNumero(abono.numero), negrita: true),
        RenglonTexto('${formatoFecha(abono.fechaHora)} ${formatoHora(abono.fechaHora)}'),
        RenglonTexto('${config.nombreCaja} · ${abono.usuarioNombre}'),
        RenglonTexto(abono.clienteNombre),
        const RenglonSeparador(),
        RenglonColumnas(t.saldoAnterior, formatoQuetzales(abono.saldoAnterior)),
        RenglonColumnas('${t.abono} (${abono.metodo})', '-${formatoQuetzales(abono.monto)}', negrita: true),
        if (abono.saldoNuevo.esNegativo)
          RenglonColumnas(t.saldoAFavor, formatoQuetzales(-abono.saldoNuevo), negrita: true)
        else
          RenglonColumnas(t.saldoNuevo, formatoQuetzales(abono.saldoNuevo), negrita: true),
        const RenglonSeparador(),
        RenglonTexto(t.noEsFactura, negrita: true),
        RenglonCodigoBarras(abono.numero),
      ],
    );
  }

  /// El Ticket de devolución: el número del Ticket original, lo devuelto, el monto y el método.
  static Documento deDevolucion(Devolucion devolucion, ConfiguracionCaja config, Textos t) {
    final datos = config.datosFiscales;
    final json = devolucion.aJson();
    return Documento(
      titulo: t.devolucionDe(devolucion.ventaNumero),
      renglones: [
        if (datos?.logo != null) RenglonLogo(datos!.logo!),
        RenglonTexto(datos?.nombreComercial ?? config.nombreNegocio, negrita: true, grande: true),
        if (datos?.direccion != null) RenglonTexto(datos!.direccion!),
        const RenglonSeparador(),
        RenglonTexto(t.ticketDeDevolucion, negrita: true),
        RenglonTexto(t.devolucionDe(devolucion.ventaNumero), negrita: true),
        RenglonTexto('${formatoFecha(devolucion.fecha)} ${formatoHora(devolucion.fecha)}'),
        RenglonTexto(config.nombreCaja),
        const RenglonSeparador(),
        for (final l in devolucion.lineas)
          RenglonColumnas(
            '${Medidas.formatoNumero(Cantidad.deNumero(l['cantidad'] as num))} ${l['unidad']} ${l['descripcion']}',
            formatoQuetzales(Dinero.deQuetzales(l['monto'] as num)),
          ),
        const RenglonSeparador(),
        RenglonColumnas(t.totalDevueltoMayusculas, formatoQuetzales(devolucion.monto), negrita: true),
        if (json['aCuenta'] case final num aCuenta when aCuenta != 0)
          RenglonColumnas(t.abonadoAlSaldo, formatoQuetzales(Dinero.deQuetzales(aCuenta))),
        if (!devolucion.dinero.esCero) RenglonColumnas(devolucion.metodo, formatoQuetzales(devolucion.dinero)),
        if (json['saldoNuevo'] case final num saldoNuevo)
          saldoNuevo < 0
              ? RenglonColumnas(t.saldoAFavor, formatoQuetzales(Dinero.deQuetzales(-saldoNuevo)), negrita: true)
              : RenglonColumnas(t.saldoNuevo, formatoQuetzales(Dinero.deQuetzales(saldoNuevo)), negrita: true),
        const RenglonSeparador(),
        RenglonTexto(t.noEsFactura, negrita: true),
      ],
    );
  }

  /// El Ticket de corte: todo lo del Turno, sin Costo ni margen.
  static Documento deCorte(Corte corte, ConfiguracionCaja config, Textos t) {
    final datos = config.datosFiscales;
    String fechaYHora(DateTime d) => '${formatoFecha(d)} ${formatoHora(d)}';
    List<Renglon> totales(String titulo, List<TotalPorMetodo> lista) => [
          if (lista.isNotEmpty) RenglonTexto(titulo, alineacion: Alineacion.izquierda, negrita: true),
          for (final m in lista) RenglonColumnas('  ${m.metodo} (${m.operaciones})', formatoQuetzales(m.total)),
        ];
    final (anuladas, totalAnuladas) = corte.anuladas;
    return Documento(
      titulo: t.corteDeCajaDe(formatoFecha(corte.fechaHora)),
      renglones: [
        RenglonTexto(datos?.nombreComercial ?? config.nombreNegocio, negrita: true, grande: true),
        const RenglonSeparador(),
        RenglonTexto(t.corteDeCajaMayusculas, negrita: true),
        RenglonTexto(config.nombreCaja),
        if (corte.abiertoEn != null) RenglonColumnas(t.apertura, fechaYHora(corte.abiertoEn!)),
        RenglonColumnas(t.cierre, fechaYHora(corte.fechaHora)),
        if (corte.rangoDeTickets case (final primero, final ultimo)) RenglonTexto(t.rangoDeTickets(primero, ultimo)),
        const RenglonSeparador(),
        RenglonColumnas(t.fondoInicial, formatoQuetzales(corte.fondoInicial)),
        ...totales(t.ventasPorMetodo, corte.porMetodo),
        ...totales(t.abonosDeFiado, corte.abonosDeFiado),
        if (!corte.vendidoAlFiado.esCero) RenglonColumnas(t.vendidoAlFiadoCorto, formatoQuetzales(corte.vendidoAlFiado)),
        if (!corte.entradas.esCero) RenglonColumnas(t.entradasDeEfectivo, formatoQuetzales(corte.entradas)),
        if (!corte.salidas.esCero) RenglonColumnas(t.salidasDeEfectivo, '-${formatoQuetzales(corte.salidas)}'),
        if (anuladas > 0) RenglonColumnas(t.anuladasN(anuladas), formatoQuetzales(totalAnuladas)),
        ...totales(t.devoluciones, corte.devoluciones),
        const RenglonSeparador(),
        RenglonColumnas(t.esperado, formatoQuetzales(corte.esperado), negrita: true),
        RenglonColumnas(t.contado, formatoQuetzales(corte.contado), negrita: true),
        RenglonColumnas(t.diferencia, formatoQuetzales(corte.diferencia), negrita: true),
        RenglonColumnas(t.seQueda, formatoQuetzales(corte.seQueda)),
        if (corte.porCajero.isNotEmpty) ...[
          const RenglonSeparador(),
          RenglonTexto(t.porCajero, alineacion: Alineacion.izquierda, negrita: true),
          for (final c in corte.porCajero) RenglonColumnas('  ${c.nombre} (${c.ventas})', formatoQuetzales(c.total)),
        ],
      ],
    );
  }

  /// El Ticket de una Venta.
  static Documento deVenta(Venta venta, ConfiguracionCaja config, Textos t) {
    final json = venta.aJson();
    final datos = config.datosFiscales;
    Dinero dinero(Object? valor) => Dinero.deQuetzales(valor as num);
    return Documento(
      titulo: t.ticketNumero(venta.numero),
      renglones: [
        if (datos?.logo != null) RenglonLogo(datos!.logo!),
        RenglonTexto(datos?.nombreComercial ?? config.nombreNegocio, negrita: true, grande: true),
        if (datos?.razonSocial != null) RenglonTexto(datos!.razonSocial!),
        if (datos?.nit != null) RenglonTexto(t.nitNumero(datos!.nit!)),
        if (datos?.direccion != null) RenglonTexto(datos!.direccion!),
        const RenglonSeparador(),
        if (venta.estado == 'anulada') RenglonTexto(t.anuladaMayusculas, negrita: true, grande: true),
        RenglonTexto(t.ticketNumero(venta.numero), negrita: true),
        RenglonTexto('${formatoFecha(venta.fechaHora)} ${formatoHora(venta.fechaHora)}'),
        RenglonTexto('${config.nombreCaja} · ${json['usuarioNombre']}'),
        if (json['receptor'] case {'tipo': final String tipo, 'documento': final String documento, 'nombre': final Object? nombre}
            when tipo != 'CF')
          RenglonTexto('$tipo: $documento${nombre == null ? '' : ' · $nombre'}')
        else
          RenglonTexto(t.consumidorFinal),
        const RenglonSeparador(),
        for (final l in (json['lineas'] as List<Object?>).cast<Map<String, Object?>>()) ...[
          RenglonColumnas(
            '${Medidas.formatoNumero(Cantidad.deNumero(l['cantidad'] as num))} ${l['unidad']} ${l['descripcion']}',
            formatoQuetzales(dinero(l['total'])),
          ),
          if (l['nota'] != null) RenglonTexto('  ${l['nota']}', alineacion: Alineacion.izquierda),
          if (((l['descuento'] as num?) ?? 0) > 0)
            RenglonColumnas('  ${t.descuento}', '-${formatoQuetzales(dinero(l['descuento']))}'),
        ],
        const RenglonSeparador(),
        RenglonColumnas(t.totalMayusculas, formatoQuetzales(venta.total), negrita: true),
        if (json['gravable'] != null) ...[
          RenglonColumnas(t.gravable, formatoQuetzales(dinero(json['gravable']))),
          RenglonColumnas(t.ivaIncluido, formatoQuetzales(dinero(json['iva']))),
        ],
        for (final p in venta.pagos) RenglonColumnas(p.metodo, formatoQuetzales(p.recibido ?? p.monto)),
        if (json['cuenta'] case {'saldoNuevo': final num saldoNuevo})
          RenglonColumnas(t.saldoNuevo, formatoQuetzales(Dinero.deQuetzales(saldoNuevo)), negrita: true),
        if (!venta.vuelto.esCero) RenglonColumnas(t.vuelto, formatoQuetzales(venta.vuelto)),
        const RenglonSeparador(),
        if (datos?.fraseIsr != null) RenglonTexto(datos!.fraseIsr!),
        RenglonTexto(t.noEsFactura, negrita: true),
        RenglonCodigoBarras(venta.numero),
      ],
    );
  }
}
