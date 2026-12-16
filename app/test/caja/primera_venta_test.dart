import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/motor_caja.dart';
import 'package:pos/caja/venta.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/local/base_local_en_memoria.dart';

import 'apoyo/api_falsa.dart';

/// Ticket 05: primera Venta de contado en la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocalEnMemoria base;
  late MotorCaja motor;
  var ahora = DateTime.utc(2026, 12, 15, 15, 30); // 9:30 AM en Guatemala

  setUp(() async {
    api = ApiFalsa()
      ..guardarProducto(productoPorPieza('refresco', 'Refresco 600 ml', 7.5))
      ..guardarProducto(productoPorPieza('pan', 'Pan dulce', 1.5));
    base = BaseLocalEnMemoria();
    motor = MotorCaja(api: api, base: base, dispositivo: api.dispositivo, usuario: duenoDePrueba, ahora: () => ahora);
    await motor.sincronizar();
  });

  Future<void> abrirYAgregar(String productoId, {int veces = 1}) async {
    final producto = (await motor.productos()).firstWhere((p) => p.id == productoId);
    for (var i = 0; i < veces; i++) {
      await motor.agregar(producto);
    }
  }

  group('Turno', () {
    test('vender sin Turno pide el Fondo inicial; al abrirlo sigue con la Venta', () async {
      final refresco = (await motor.productos()).first;

      expect(await motor.turnoAbierto(), isNull);
      expect(() => motor.agregar(refresco), throwsA(isA<SinTurnoAbierto>()));

      await motor.abrirTurno(Dinero.cero);
      await motor.agregar(refresco);

      expect((await motor.turnoAbierto())!.fondoInicial, Dinero.cero);
      expect(motor.ventaEnCurso.lineas, hasLength(1));
    });

    test('a lo más un Turno abierto por Caja', () async {
      await motor.abrirTurno(const Dinero(20000));

      expect(() => motor.abrirTurno(Dinero.cero), throwsA(isA<TurnoYaAbierto>()));
    });

    test('el Turno abierto se recuerda aunque se reinicie la app', () async {
      await motor.abrirTurno(const Dinero(20000));

      final otraVez = MotorCaja(api: api, base: base, dispositivo: api.dispositivo, usuario: duenoDePrueba);

      expect((await otraVez.turnoAbierto())!.fondoInicial, const Dinero(20000));
    });
  });

  group('Venta en curso', () {
    setUp(() => motor.abrirTurno(Dinero.cero));

    test('tocar un Producto por pieza agrega 1, y tocarlo otra vez suma a la misma línea', () async {
      await abrirYAgregar('refresco', veces: 2);
      await abrirYAgregar('pan');

      final venta = motor.ventaEnCurso;
      expect(venta.lineas.map((l) => (l.descripcion, l.cantidad)), [
        ('Refresco 600 ml', Cantidad.entera(2)),
        ('Pan dulce', Cantidad.entera(1)),
      ]);
      expect(venta.total, const Dinero(1650));
    });

    test('se puede cambiar la Cantidad, quitar una línea o vaciar la Venta', () async {
      await abrirYAgregar('refresco');
      await abrirYAgregar('pan');

      motor.cambiarCantidad(0, Cantidad.entera(4));
      expect(motor.ventaEnCurso.total, const Dinero(3150));

      motor.quitarLinea(1);
      expect(motor.ventaEnCurso.lineas.single.descripcion, 'Refresco 600 ml');
      expect(motor.ventaEnCurso.total, const Dinero(3000));

      motor.vaciar();
      expect(motor.ventaEnCurso.lineas, isEmpty);
      expect(motor.ventaEnCurso.total, Dinero.cero);
    });

    test('no acepta una Cantidad con decimales en un Producto por pieza ni una Cantidad cero', () async {
      await abrirYAgregar('refresco');

      expect(() => motor.cambiarCantidad(0, const Cantidad(1500)), throwsA(isA<CantidadNoPermitida>()));
      expect(() => motor.cambiarCantidad(0, Cantidad.cero), throwsA(isA<CantidadNoPermitida>()));
    });
  });

  group('Cobrar en efectivo', () {
    setUp(() => motor.abrirTurno(Dinero.cero));

    test('muestra el vuelto', () async {
      await abrirYAgregar('refresco', veces: 2);

      final venta = await motor.cobrar([Pago.efectivo(const Dinero(2000))]);

      expect(venta.total, const Dinero(1500));
      expect(venta.vuelto, const Dinero(500));
      expect(motor.ventaEnCurso.lineas, isEmpty);
    });

    test('no cobra si el efectivo no alcanza ni una Venta vacía', () async {
      expect(() => motor.cobrar([Pago.efectivo(const Dinero(100))]), throwsA(isA<VentaVacia>()));

      await abrirYAgregar('refresco');
      expect(() => motor.cobrar([Pago.efectivo(const Dinero(500))]), throwsA(isA<PagoInsuficiente>()));
      expect(motor.ventaEnCurso.lineas, hasLength(1));
    });

    test('la Venta guarda todo lo que pide el spec', () async {
      await abrirYAgregar('refresco', veces: 2);
      await abrirYAgregar('pan');
      final turno = await motor.turnoAbierto();

      final venta = await motor.cobrar([Pago.efectivo(const Dinero(2000))]);
      final guardada = (await motor.ventasDelTurno()).single.aJson();

      expect(guardada['id'], venta.id);
      expect(guardada['id'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(guardada['fechaHora'], '2026-12-15T09:30:00-06:00');
      expect(guardada['moneda'], 'GTQ');
      expect(guardada['regimen'], 'General');
      expect(guardada['cajaId'], 'disp-1');
      expect(guardada['turnoId'], turno!.id);
      expect(guardada['usuarioId'], 'u-dueno');
      expect(guardada['usuarioNombre'], 'Don Beto');
      expect(guardada['numero'], 'C1-0001');
      expect(guardada['receptor'], {'tipo': 'CF', 'documento': null, 'nombre': null});
      expect(guardada['estado'], 'vigente');
      expect(guardada['total'], 16.5);
      expect(guardada['gravable'], 14.73);
      expect(guardada['iva'], 1.77);
      expect(guardada['pagos'], [
        {'metodo': 'Efectivo', 'monto': 16.5, 'recibido': 20.0, 'comprobante': null},
      ]);
      expect(guardada['vuelto'], 3.5);
      expect(guardada['lineas'], [
        {
          'productoId': 'refresco',
          'presentacionId': null,
          'descripcion': 'Refresco 600 ml',
          'cantidad': 2.0,
          'unidad': 'pza',
          'nota': null,
          'precioLista': 7.5,
          'precioCobrado': 7.5,
          'descuento': 0.0,
          'total': 15.0,
          'gravable': 13.39,
          'iva': 1.61,
          'costo': null,
          'autorizadoPor': null,
        },
        {
          'productoId': 'pan',
          'presentacionId': null,
          'descripcion': 'Pan dulce',
          'cantidad': 1.0,
          'unidad': 'pza',
          'nota': null,
          'precioLista': 1.5,
          'precioCobrado': 1.5,
          'descuento': 0.0,
          'total': 1.5,
          'gravable': 1.34,
          'iva': 0.16,
          'costo': null,
          'autorizadoPor': null,
        },
      ]);
      expect(guardada['marcas'], isEmpty);
      expect(guardada['fel'], {
        'estado': null,
        'tipo': null,
        'uuid': null,
        'serie': null,
        'numero': null,
        'certificador': null,
        'numeroAcceso': null,
        'xml': null,
      });
    });

    test('las Ventas se numeran en la serie de la Caja y un número nunca se reutiliza', () async {
      final numeros = <String>[];
      for (var i = 0; i < 3; i++) {
        await abrirYAgregar('pan');
        numeros.add((await motor.cobrar([Pago.efectivo(const Dinero(150))])).numero);
      }
      // Una Venta que se vacía antes de cobrar no gasta número.
      await abrirYAgregar('pan');
      motor.vaciar();
      await abrirYAgregar('pan');
      numeros.add((await motor.cobrar([Pago.efectivo(const Dinero(150))])).numero);

      expect(numeros, ['C1-0001', 'C1-0002', 'C1-0003', 'C1-0004']);

      // Tras reiniciar la app sigue la serie.
      final otraVez = MotorCaja(api: api, base: base, dispositivo: api.dispositivo, usuario: duenoDePrueba);
      await otraVez.agregar((await otraVez.productos()).last);
      expect((await otraVez.cobrar([Pago.efectivo(const Dinero(150))])).numero, 'C1-0005');
    });
  });
}
