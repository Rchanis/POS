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
import 'package:pos/pantallas/hoja.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa()..encendidas = {Funcion.encargos};
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  /// Con el Turno abierto, un Encargo con esas cosas en la tienda y, si se dice, un Anticipo en efectivo.
  Future<void> abrir(
    WidgetTester tester,
    Usuario usuario, {
    Map<String, String> cosas = const {'Refrigeradora': '3240'},
    String? anticipo,
    String fondo = '0',
    Size tamano = celular,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    api.anotados = [
      Encargo(
        id: 'e1',
        clienteId: 'c1',
        anotadoEn: DateTime.utc(2027, 1, 9, 15),
        lineas: [
          for (final MapEntry(key: nombre, value: precio) in cosas.entries)
            LineaDeEncargo(
              id: nombre,
              descripcion: nombre,
              cantidad: Decimal.one,
              precio: d(precio),
              costoEstimado: d('777.77'),
              estado: EstadoDeLinea.tienda,
            ),
        ],
      ),
    ];
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    await caja.turnos.abrir(d(fondo));
    if (anticipo != null) {
      await caja.turnos.recibir(
        'e1',
        monto: d(anticipo),
        metodo: MetodoDePago.efectivo,
      );
    }
    caja.salir();
    await tester.pumpWidget(App(caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text(usuario.nombre));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> irAEntregar(WidgetTester tester) async {
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Entregar y cobrar');
  }

  Future<void> escribir(
    WidgetTester tester,
    String nombre,
    String texto,
  ) async {
    await tester.enterText(find.widgetWithText(TextField, nombre), texto);
    await tester.pumpAndSettle();
  }

  bool sePuede(WidgetTester tester, String boton) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, boton).last)
      .enabled;

  Finder dato(String nombre, String valor) => find.byWidgetPredicate(
    (w) => w is Dato && w.nombre == nombre && w.valor == valor,
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre, el Cajero entrega Q3,240, cobra Q1,770 y corta', (
      tester,
    ) async {
      await abrir(tester, cajero, anticipo: '1470', tamano: tamano);
      await irAEntregar(tester);

      expect(dato('Total de lo que se lleva', 'Q3,240.00'), findsOneWidget);
      expect(dato('Anticipo que se usa', 'Q1,470.00'), findsOneWidget);
      expect(dato('A cobrar', 'Q1,770.00'), findsOneWidget);
      expect(find.text('Fiado'), findsNothing);
      await escribir(tester, 'Recibido en efectivo', '1700');
      expect(sePuede(tester, 'Cobrar y entregar'), isFalse);
      await escribir(tester, 'Recibido en efectivo', '1800');
      expect(dato('Vuelto', 'Q30.00'), findsOneWidget);
      await tocar(tester, 'Cobrar y entregar');

      expect(find.text('Ticket C1-0002'), findsWidgets);
      expect(find.text('Este documento no es una factura'), findsOneWidget);
      expect(dato('Total', 'Q3,240.00'), findsOneWidget);
      expect(dato('Anticipo', 'Q1,470.00'), findsOneWidget);
      expect(dato('Vuelto', 'Q30.00'), findsOneWidget);
      expect(find.textContaining('777'), findsNothing);
      await tocar(tester, 'Cerrar');
      expect(find.text('Entregar y cobrar'), findsNothing);

      await tocar(tester, 'Inicio');
      await tocar(tester, 'Corte de caja');
      await escribir(tester, 'Efectivo contado', '3240');
      await tocar(tester, 'Guardar Corte');
      expect(find.text('Cuadra'), findsOneWidget);
      expect(dato('Ventas', 'Q1,770.00'), findsOneWidget);
      expect(dato('Anticipos', 'Q1,470.00'), findsOneWidget);
      expect(dato('Anticipo (1)', 'Q1,470.00'), findsOneWidget);
      expect(dato('Esperado', 'Q3,240.00'), findsOneWidget);
    });
  }

  testWidgets('se marca lo que se lleva y lo demás queda abierto', (
    tester,
  ) async {
    await abrir(
      tester,
      cajero,
      cosas: {'Silla': '1000', 'Mesa': '600'},
      anticipo: '1200',
    );
    await irAEntregar(tester);
    await tester.tap(find.byKey(const ValueKey('entrega-Silla')));
    await tester.tap(find.byKey(const ValueKey('entrega-Mesa')));
    await tester.pumpAndSettle();
    expect(sePuede(tester, 'Entregar'), isFalse);
    await tester.tap(find.byKey(const ValueKey('entrega-Silla')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Queda abierto lo que falta:'), findsOneWidget);
    expect(find.text('¿Cómo paga?'), findsNothing);
    await tocar(tester, 'Entregar');
    await tocar(tester, 'Cerrar');

    expect(dato('Anticipo sin usar', 'Q200.00'), findsOneWidget);
    expect(dato('Falta', 'Q400.00'), findsOneWidget);
    expect(find.text('Entregar y cobrar'), findsOneWidget);
  });

  testWidgets('se paga con varios métodos, con Fiado y su Saldo nuevo', (
    tester,
  ) async {
    api
      ..ponerFiado('c1', true, d('100'))
      ..conComprobante = {MetodoDePago.tarjeta};
    await abrir(tester, cajero, cosas: {'Silla': '500'});
    await irAEntregar(tester);
    await tocar(tester, 'Pagar con varios métodos');
    await escribir(tester, 'Efectivo', '200');
    await escribir(tester, 'Tarjeta', '150');
    expect(dato('Falta por pagar', 'Q150.00'), findsOneWidget);
    await escribir(tester, 'Fiado', '150');
    expect(dato('Saldo nuevo', 'Q150.00'), findsOneWidget);
    expect(
      find.text('Pasa de su Límite de Fiado, que es Q100.00.'),
      findsOneWidget,
    );
    expect(sePuede(tester, 'Cobrar y entregar'), isFalse); // el Comprobante
    await escribir(tester, 'Número de referencia', 'A-77');
    await tocar(tester, 'Cobrar y entregar');

    expect(dato('Número de referencia', 'A-77'), findsOneWidget);
    expect(dato('Fiado', 'Q150.00'), findsOneWidget);
    expect(dato('Saldo nuevo', 'Q150.00'), findsOneWidget);
    expect(api.anotados.single.ventas.single.pagos.map((p) => p.forma), [
      FormaDePago.efectivo,
      FormaDePago.tarjeta,
      FormaDePago.fiado,
    ]);
  });

  testWidgets(
    'dice cuánto devolver; si no hay efectivo, se deja para después',
    (tester) async {
      await abrir(tester, cajero, cosas: {'Silla': '500'}, anticipo: '500');
      await caja.turnos.cortar(d('500'));
      await caja.turnos.abrir(d('20'));
      api.cambiarElPrecio('e1', 'Silla', d('420'));
      await caja.sincronizar();
      await tester.pumpAndSettle();
      await irAEntregar(tester);

      expect(
        find.text('Sobran Q80.00 del Anticipo: devuélvaselos al Cliente.'),
        findsOneWidget,
      );
      await tocar(tester, 'Entregar');
      expect(find.textContaining('no hay tanto efectivo'), findsOneWidget);
      await tocar(tester, 'Después');
      await tocar(tester, 'Entregar');
      await tocar(tester, 'Cerrar');

      await tocar(tester, 'Inicio');
      expect(find.text('Encargos con dinero por resolver'), findsOneWidget);
      await tocar(tester, 'Hay que devolver Q80.00 al Cliente.');
      await tocar(tester, 'Devolver lo que sobra');
      await tocar(tester, 'Transferencia');
      await tocar(tester, 'Devolver Q80.00');

      expect(find.text('Anticipo devuelto'), findsOneWidget);
      expect(find.text('Devolver lo que sobra'), findsNothing);
      expect(api.anotados.single.devueltos.single.monto, d('80'));
    },
  );

  testWidgets('si otro cambió el precio, lo dice y trae las cifras de hoy', (
    tester,
  ) async {
    await abrir(tester, cajero, cosas: {'Silla': '500'});
    await irAEntregar(tester);
    api.cambiarElPrecio('e1', 'Silla', d('550'));
    await tocar(tester, 'Cobrar y entregar');

    expect(find.textContaining('Algo cambió en este Encargo'), findsOneWidget);
    expect(dato('A cobrar', 'Q550.00'), findsOneWidget);
    await tocar(tester, 'Cobrar y entregar');
    expect(find.text('Ticket C1-0001'), findsWidgets);
  });

  testWidgets('una entrega sin conexión que falló se ve y se reintenta', (
    tester,
  ) async {
    await abrir(tester, cajero, cosas: {'Silla': '500'});
    api.conectada = false;
    await irAEntregar(tester);
    await tocar(tester, 'Cobrar y entregar');
    await tocar(tester, 'Cerrar');
    expect(find.textContaining('Sin subir'), findsWidgets);
    final id = base.cola('n1').single.id;
    api
      ..conectada = true
      ..rechazosDeCola[id] = 'numero_repetido';
    await caja.sincronizar();
    await tester.pumpAndSettle();

    await tocar(tester, 'Ver');
    expect(find.text('Ticket C1-0001 · Q500.00 · Marta Pérez'), findsOneWidget);
    expect(find.text('Descartar'), findsNothing);
    api.rechazosDeCola.clear();
    await tocar(tester, 'Reintentar');
    expect(api.anotados.single.ventas.single.total, d('500'));
  });

  testWidgets('el Dueño permite fiar, pone el Límite y ve quién lo pasó', (
    tester,
  ) async {
    await abrir(tester, dueno, cosas: {'Silla': '500'});
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Fiado del Cliente');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await escribir(tester, 'Límite de Fiado', '300');
    await tocar(tester, 'Guardar');
    await tocar(tester, 'Entregar y cobrar');
    await tocar(tester, 'Fiado');
    await tocar(tester, 'Cobrar y entregar');
    await tocar(tester, 'Cerrar');
    await tocar(tester, 'Inicio');

    expect(find.text('Clientes sobre su Límite de Fiado'), findsOneWidget);
    expect(find.text('Debe Q500.00 · Límite Q300.00'), findsOneWidget);
    await tocar(tester, 'Configuración');
    await tocar(tester, 'No dejar pasar del Límite');
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('No dejar pasar del Límite'),
          matching: find.byType(Row),
        ),
        matching: find.byType(Switch),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.limiteBloquea, isTrue);
  });

  testWidgets('el Cajero no ve el Fiado del Cliente ni quién pasó su Límite', (
    tester,
  ) async {
    api.ponerFiado('c1', true, d('0'));
    await abrir(tester, cajero, cosas: {'Silla': '500'});
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    expect(find.text('Fiado del Cliente'), findsNothing);
    await tocar(tester, 'Entregar y cobrar');
    await tocar(tester, 'Fiado');
    await tocar(tester, 'Cobrar y entregar');
    await tocar(tester, 'Cerrar');
    await tocar(tester, 'Inicio');
    expect(find.text('Clientes sobre su Límite de Fiado'), findsNothing);
  });
}
