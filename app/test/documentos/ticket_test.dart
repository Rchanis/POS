import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/documentos/documento.dart';
import 'package:pos/documentos/ticket.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/l10n/textos_es.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import '../caja/apoyo/api_falsa.dart';

/// Ticket 09: el modelo del Ticket se arma sin pantalla ni impresora.
void main() {
  final t = TextosEs();

  Future<(Venta, ConfiguracionCaja)> vender({String regimen = 'General'}) async {
    final api = ApiFalsa(nombreNegocio: 'Ferretería El Clavo')
      ..regimen = regimen
      ..datosFiscales = {
        'nit': '1234567-8',
        'razonSocial': 'Roberto Pérez',
        'nombreComercial': 'Ferretería El Clavo',
        'establecimiento': '1',
        'direccion': '3a calle 4-15 zona 1',
        'fraseIsr': 'Sujeto a pagos trimestrales ISR',
        'logo': 'iVBORw0KGgo=',
      }
      ..guardarProducto(productoPorPieza('refresco', 'Refresco 600 ml', 7.5))
      ..guardarProducto({
        ...productoPorPieza('tubo', 'Tubo PVC 1/2"', 12),
        'unidadBase': {'codigo': 'm', 'nombre': 'metro', 'plural': 'metros', 'decimales': 2},
      });
    final motor = MotorCaja(
      api: api,
      base: BaseLocalEnMemoria(),
      dispositivo: api.dispositivo,
      usuario: duenoDePrueba,
      ahora: () => DateTime.utc(2026, 12, 15, 15, 30),
    );
    await motor.sincronizar();
    await motor.abrirTurno(Dinero.cero);
    final productos = await motor.productos();
    await motor.agregar(productos[0]);
    await motor.agregar(productos[0]);
    await motor.agregar(productos[1]);
    motor.cambiarCantidad(1, const Cantidad(2500));
    final venta = await motor.cobrar([Pago.efectivo(const Dinero(5000))]);
    return (venta, (await motor.configuracion())!);
  }

  test('muestra logo, nombre, número, líneas con Cantidad y unidad, total, método y la leyenda', () async {
    final (venta, config) = await vender();

    final ticket = Ticket.deVenta(venta, config, t);
    final texto = ticket.comoTexto(columnas: 32);

    expect(ticket.renglones.first, isA<RenglonLogo>());
    expect(texto, contains('Ferretería El Clavo'));
    expect(texto, contains('NIT 1234567-8'));
    expect(texto, contains('Ticket C1-0001'));
    expect(texto, contains('15/12/2026 9:30 AM'));
    expect(texto, contains('2 pza Refresco 600 ml'));
    expect(texto, contains('2.5 m Tubo PVC 1/2"'));
    expect(texto, contains('Q15.00'));
    expect(texto, contains('Q30.00'));
    expect(texto, contains('TOTAL'));
    expect(texto, contains('Q45.00'));
    expect(texto, contains('Efectivo'));
    expect(texto, contains('Vuelto'));
    expect(texto, contains('Q5.00'));
    expect(texto, contains('Este documento no es una factura'));
  });

  test('el Ticket de Abono muestra Saldo anterior, monto y Saldo nuevo con su número', () async {
    final abono = Abono({
      'id': 'a1', 'numero': 'C1-0007', 'clienteId': 'c-rosa', 'clienteNombre': 'Doña Rosa', 'metodo': 'Efectivo',
      'monto': 30, 'saldoAnterior': 100, 'saldoNuevo': 70, 'usuarioNombre': 'Don Beto',
      'fechaHora': '2026-12-15T15:30:00Z',
    });
    final (_, config) = await vender();

    final texto = Ticket.deAbono(abono, config, t).comoTexto(columnas: 40);

    expect(texto, contains('TICKET DE ABONO'));
    expect(texto, contains('Abono C1-0007'));
    expect(texto, contains('Doña Rosa'));
    expect(texto, contains('Saldo anterior'));
    expect(texto, contains('Q100.00'));
    expect(texto, contains('-Q30.00'));
    expect(texto, contains('SALDO NUEVO'));
    expect(texto, contains('Q70.00'));
  });

  test('el Ticket de devolución lleva el número original, lo devuelto, el monto y el método', () async {
    final (_, config) = await vender();
    final devolucion = Devolucion({
      'id': 'd1', 'ventaNumero': 'C1-0001', 'turnoId': 't', 'metodo': 'Tarjeta', 'monto': 18, 'dinero': 18,
      'fecha': '2026-12-15T15:30:00Z',
      'lineas': [
        {'indice': 0, 'descripcion': 'Tubo PVC', 'cantidad': 1.5, 'unidad': 'm', 'monto': 18, 'destino': 'existencias'},
      ],
    });

    final texto = Ticket.deDevolucion(devolucion, config, t).comoTexto(columnas: 40);

    expect(texto, contains('TICKET DE DEVOLUCIÓN'));
    expect(texto, contains('Devolución de C1-0001'));
    expect(texto, contains('1.5 m Tubo PVC'));
    expect(texto, contains('Tarjeta'));
    expect(texto, contains('Q18.00'));
  });

  test('Régimen General desglosa el IVA incluido', () async {
    final (venta, config) = await vender();

    final texto = Ticket.deVenta(venta, config, t).comoTexto();

    expect(texto, contains('Gravable'));
    expect(texto, contains('Q40.18'));
    expect(texto, contains('IVA incluido'));
    expect(texto, contains('Q4.82'));
  });

  test('Pequeño Contribuyente no desglosa el IVA', () async {
    final (venta, config) = await vender(regimen: 'PequenoContribuyente');

    final texto = Ticket.deVenta(venta, config, t).comoTexto();

    expect(texto, isNot(contains('IVA')));
    expect(texto, isNot(contains('Gravable')));
  });

  test('lleva un código de barras con su número', () async {
    final (venta, config) = await vender();

    final ticket = Ticket.deVenta(venta, config, t);

    expect(ticket.renglones.whereType<RenglonCodigoBarras>().single.valor, 'C1-0001');
  });

  test('respeta el ancho en columnas', () async {
    final (venta, config) = await vender();

    for (final columnas in [32, 48]) {
      final lineas = Ticket.deVenta(venta, config, t).comoTexto(columnas: columnas).split('\n');
      expect(lineas.every((l) => l.length <= columnas), isTrue, reason: '$columnas columnas');
    }
  });
}
