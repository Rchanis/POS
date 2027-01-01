import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/venta.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

/// El efectivo, los gastos, la ganancia y los Viajes anteriores en las pantallas de Compras y en el Corte.
void main() {
  late ApiFalsa api;

  setUp(
    () => api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..minimos = {'p1': d('3')}
      ..anotados = [
        Encargo(
          id: 'e1',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            LineaDeEncargo(
              id: 'l1',
              descripcion: 'Silla',
              cantidad: d('2'),
              precio: d('342'),
            ),
          ],
        ),
      ],
  );

  Future<Caja> abrir(
    WidgetTester tester, {
    Size tamano = celular,
    bool conTurno = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    final base = BaseLocalSqlite.enMemoria();
    addTearDown(base.cerrar);
    final caja = Caja(api: api, base: base);
    await tester.pumpWidget(App(caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana'));
    await tester.pumpAndSettle();
    if (conTurno) {
      await caja.turnos.registrar();
      await caja.turnos.abrir(d('1000'));
      await tester.pumpAndSettle();
    }
    return caja;
  }

  /// Baja hasta que se ve, también lo que todavía no se ha dibujado.
  Future<void> bajarA(WidgetTester tester, Finder que) => tester
      .scrollUntilVisible(que, 100, scrollable: find.byType(Scrollable).last);

  Future<void> tocar(WidgetTester tester, String texto) async {
    if (find.text(texto).evaluate().isEmpty) {
      await bajarA(tester, find.text(texto));
    }
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String campo, String texto) async {
    await tester.enterText(find.widgetWithText(TextField, campo), texto);
    await tester.pumpAndSettle();
  }

  Future<void> comprar(WidgetTester tester, Caja caja) async {
    for (final (nombre, precio) in [('Silla', '300'), ('Arroz 10 lb', null)]) {
      final cosa = caja.compras.cosas.singleWhere((c) => c.nombre == nombre);
      await caja.compras.comprar(
        cosa,
        cantidad: cosa.cantidad,
        proveedorId: null,
        precio: precio == null ? null : d(precio),
      );
    }
    await tester.pumpAndSettle();
  }

  /// El monto que está en la misma línea que [nombre].
  void dice(String nombre, String monto) => expect(
    find.descendant(
      of: find.ancestor(
        of: find.text(nombre).last,
        matching: find.byType(Wrap),
      ),
      matching: find.text(monto),
    ),
    findsOneWidget,
    reason: '$nombre $monto',
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre: saca efectivo, anota gastos y ve la ganancia', (
      tester,
    ) async {
      final caja = await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      if (tamano == celular) await tocar(tester, 'Ver Viaje');

      await tocar(tester, 'Efectivo que lleva');
      await escribir(tester, 'Monto', '700.50');
      await tocar(tester, 'Sacar efectivo');
      await tocar(tester, 'Agregar gasto');
      await tocar(tester, 'Gasolina');
      await escribir(tester, 'Monto', '150');
      await tocar(tester, 'Guardar gasto');
      await comprar(tester, caja);

      dice('Efectivo que sacó de la Caja', 'Q700.50');
      dice('Comprado', 'Q600.00');
      dice('Gasolina', 'Q150.00');
      dice('Ganancia de los Encargos', 'Q84.00');
      dice('Ganancia al vender lo de la tienda', 'Q0.00');
      dice('Menos gastos del Viaje', '−Q150.00');
      dice('Ganancia esperada', '−Q66.00');
      expect(find.text('No cuenta 1 cosa sin precio.'), findsOneWidget);

      await tocar(tester, 'Quitar');
      dice('Ganancia esperada', 'Q84.00');
      expect(find.text('Gasolina'), findsNothing);

      if (tamano == celular) {
        await tocar(tester, 'Volver');
        expect(find.text('2 × Silla'), findsOneWidget);
      }
    });
  }

  testWidgets('sin Turno pide el Fondo inicial y sigue', (tester) async {
    final caja = await abrir(tester, conTurno: false);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Ver Viaje');
    await tocar(tester, 'Efectivo que lleva');
    expect(find.textContaining('no es una Caja'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // se quita el aviso
    await tester.pumpAndSettle();

    await caja.turnos.registrar();
    await tocar(tester, 'Efectivo que lleva');
    await escribir(tester, 'Fondo inicial', '200');
    await tocar(tester, 'Abrir Turno');
    await escribir(tester, 'Monto', '0');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Sacar efectivo'),
          )
          .onPressed,
      isNull,
    );
    // Más de lo que hay no dice cuánto hay.
    await escribir(tester, 'Monto', '500');
    await tocar(tester, 'Sacar efectivo');

    expect(caja.turnos.abierto!.esperado, d('-300'));
    dice('Efectivo que sacó de la Caja', 'Q500.00');
  });

  testWidgets('el Corte del Cajero resta la Salida sin decir nada del Viaje', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await comprar(tester, caja);
    await caja.turnos.sacarParaElViaje(d('300'));
    await caja.compras.dinero.anotarGasto('Gasolina', d('150'), viajeId: 'v1');
    caja.salir();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Luis'));
    await tester.pumpAndSettle();
    expect(find.text('Compras'), findsNothing);

    await tocar(tester, 'Corte de caja');
    expect(find.textContaining('700'), findsNothing);
    await escribir(tester, 'Efectivo contado', '700');
    await tocar(tester, 'Guardar Corte');

    expect(find.text('Cuadra'), findsOneWidget);
    dice('Salidas de efectivo', '−Q300.00');
    dice('Esperado', 'Q700.00');
    for (final secreto in ['Viaje', 'Gasolina', 'Ganancia', '150.00']) {
      expect(find.textContaining(secreto), findsNothing);
    }
  });

  testWidgets('un Corte con Anticipo, entrega y Salida suma cada uno una vez', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await caja.turnos.recibir(
      'e1',
      monto: d('200'),
      metodo: MetodoDePago.efectivo,
    );
    await caja.turnos.sacarParaElViaje(d('300'));
    await caja.compras.dinero.anotarGasto('Gasolina', d('150'), viajeId: 'v1');
    await comprar(tester, caja);
    await caja.viaje.llego(await caja.viaje.porLlegar());
    await caja.entregas.entregar(
      'e1',
      lineas: {'l1'},
      pagos: [
        Pago(forma: FormaDePago.efectivo, monto: d('484'), recibido: d('500')),
      ],
    );
    await tester.pumpAndSettle();

    await tocar(tester, 'Inicio');
    await tocar(tester, 'Corte de caja');
    await escribir(tester, 'Efectivo contado', '1384');
    await tocar(tester, 'Guardar Corte');

    expect(find.text('Cuadra'), findsOneWidget);
    dice('Ventas', 'Q484.00');
    dice('Anticipos', 'Q200.00');
    dice('Salidas de efectivo', '−Q300.00');
    dice('Esperado', 'Q1,384.00');
    expect(api.turnos.values.single['esperado'], '1384');
  });

  testWidgets('con Compras apagada no aparece y el Corte sigue cuadrando', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await caja.turnos.sacarParaElViaje(d('300'));
    await caja.cambiarFuncion(Funcion.compras, false);
    await caja.cambiarFuncion(Funcion.encargos, false);
    await tester.pumpAndSettle();
    expect(find.text('Compras'), findsNothing);

    await tocar(tester, 'Corte de caja');
    await escribir(tester, 'Efectivo contado', '700');
    await tocar(tester, 'Guardar Corte');
    expect(find.text('Cuadra'), findsOneWidget);
  });

  testWidgets('con solo Compras el Turno se abre y se corta desde el inicio', (
    tester,
  ) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester);
    await tocar(tester, 'Corte de caja');
    await escribir(tester, 'Efectivo contado', '1000');
    await tocar(tester, 'Guardar Corte');
    expect(find.text('Anticipos'), findsNothing);
    await tocar(tester, 'Cerrar');
    expect(find.text('Ver último Corte'), findsOneWidget);
    expect(find.text('Abrir Turno'), findsOneWidget);
  });

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre: los Viajes anteriores con su detalle', (
      tester,
    ) async {
      final caja = await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      await tocar(tester, 'Viajes');
      expect(find.textContaining('Todavía no hay Viajes'), findsOneWidget);

      await comprar(tester, caja);
      await caja.turnos.sacarParaElViaje(d('700'));
      await caja.compras.dinero.anotarGasto(
        'Gasolina',
        d('150'),
        viajeId: 'v1',
      );
      await tester.pumpAndSettle();
      await api.llego(
        dueno,
        await api.porLlegar(dueno),
        DateTime(2026, 12, 31),
      );
      await tocar(tester, 'Comprar');
      await tocar(tester, 'Viajes');
      expect(
        find.text('2 cosas · Q600.00 · gastos Q150.00 · Falta 1 precio.'),
        findsOneWidget,
      );
      expect(find.text('−Q66.00'), findsOneWidget);

      await tocar(tester, '31/12/2026');
      expect(find.text('Viaje del 31/12/2026'), findsOneWidget);
      dice('Efectivo que sacó de la Caja', 'Q700.00');
      dice('Ganancia esperada', '−Q66.00');
      expect(find.text('Efectivo que lleva'), findsNothing);
      await bajarA(tester, find.text('Gana Q84.00'));
      await bajarA(tester, find.text('Sin precio'));

      // Un gasto que se quedó sin anotar.
      await tocar(tester, 'Agregar gasto');
      await tocar(tester, 'Parqueo');
      await escribir(tester, 'Monto', '25');
      await tocar(tester, 'Guardar gasto');
      dice('Parqueo', 'Q25.00');
      dice('Ganancia esperada', '−Q91.00');
    });
  }

  testWidgets('sin internet el historial lo dice y los gastos se anotan', (
    tester,
  ) async {
    await abrir(tester);
    api.conectada = false;
    await tocar(tester, 'Compras');
    await tocar(tester, 'Ver Viaje');
    await tocar(tester, 'Agregar gasto');
    await escribir(tester, '¿En qué?', 'Peaje');
    await escribir(tester, 'Monto', '20');
    await tocar(tester, 'Guardar gasto');
    dice('Peaje', 'Q20.00');

    await tocar(tester, 'Viajes');
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('lo que no subió se ve: la Salida y el gasto', (tester) async {
    final caja = await abrir(tester);
    api.conectada = false;
    await caja.turnos.sacarParaElViaje(d('300'));
    await caja.compras.dinero.anotarGasto('Flete', d('40'), viajeId: null);
    api
      ..conectada = true
      ..rechazosDeCola = {
        caja.cola.de('salida_de_efectivo').single.id: 'turno_desconocido',
        caja.cola.de('gasto').single.id: 'viaje_desconocido',
      };
    await caja.sincronizar();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Salida de efectivo · Q300.00 · '),
      findsOneWidget,
    );
    await tocar(tester, 'Cerrar');
    expect(find.text('1 cambio de Compras no se pudo subir.'), findsOneWidget);
    await tocar(tester, 'Ver');
    expect(find.text('Gasto del Viaje: Flete · Q40.00'), findsOneWidget);
    await tocar(tester, 'Descartar');
    expect(find.text('1 cambio de Compras no se pudo subir.'), findsNothing);
  });
}
