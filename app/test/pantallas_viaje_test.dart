import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;

  Encargo encargo(String id, String cosa, EstadoDeLinea estado) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: cosa,
        cantidad: Decimal.one,
        precio: d('342'),
        estado: estado,
      ),
    ],
  );

  setUp(
    () => api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..loQueHay = [Existencias(productoId: 'p1', cantidad: d('2'))]
      ..minimos = {'p1': d('4')}
      ..anotados = [encargo('e1', 'Silla', EstadoDeLinea.pendiente)],
  );

  Future<Caja> abrir(
    WidgetTester tester, {
    Usuario usuario = dueno,
    Size tamano = celular,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    final base = BaseLocalSqlite.enMemoria();
    addTearDown(base.cerrar);
    final caja = Caja(api: api, base: base);
    await tester.pumpWidget(App(caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text(usuario.nombre));
    await tester.pumpAndSettle();
    return caja;
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> marcar(WidgetTester tester, String nombre) async {
    await tester.tap(find.byKey(ValueKey('marcar-$nombre')));
    await tester.pumpAndSettle();
  }

  final llego = find.widgetWithText(FilledButton, 'Llegó');

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre, de la lista a Listos para entregar', (
      tester,
    ) async {
      await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      await tocar(tester, 'Llegó');
      expect(find.text('No hay nada en camino'), findsOneWidget);
      expect(llego, findsNothing);

      await tocar(tester, 'Comprar');
      await marcar(tester, 'Silla');
      await marcar(tester, 'Arroz 10 lb');
      await tocar(tester, 'Llegó');
      expect(find.text('¿Ya llegó a la tienda?'), findsOneWidget);
      expect(find.text('Apartado para Clientes'), findsOneWidget);
      expect(find.text('Marta Pérez'), findsOneWidget);
      expect(find.text('Entra a Existencias'), findsOneWidget);
      expect(find.text('6 × Arroz 10 lb'), findsOneWidget);
      expect(
        find.text(
          'Faltan 2 precios. Puede seguir y escribirlo después en Entradas.',
        ),
        findsOneWidget,
      );

      await tester.tap(llego);
      await tester.pumpAndSettle();
      expect(find.text('Llegó todo'), findsOneWidget);
      expect(find.text('Listos para entregar'), findsOneWidget);
      expect(find.text('Silla · falta Q342.00'), findsOneWidget);

      await tocar(tester, 'Entradas');
      expect(find.text('Entradas sin costo'), findsOneWidget);
      await tocar(tester, 'Poner costo');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Guardar costo'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Costo c/u'),
        '48.50',
      );
      await tester.pumpAndSettle();
      await tocar(tester, 'Guardar costo');
      expect(api.completados.single.$2, d('48.50'));
      expect(find.text('Entradas sin costo'), findsNothing);
    });
  }

  testWidgets('mientras guarda no se puede tocar dos veces', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Silla');
    await tocar(tester, 'Llegó');
    final respuesta = Completer<void>();
    api.demoraDeViaje = respuesta.future;

    await tester.tap(llego);
    await tester.pump();
    await tester.tap(llego);
    await tester.pump();
    expect(tester.widget<FilledButton>(llego).onPressed, isNull);
    respuesta.complete();
    await tester.pumpAndSettle();

    expect(api.llegadasPedidas, hasLength(1));
  });

  testWidgets('si otro cambió lo comprado, lo dice y muestra lo de ahora', (
    tester,
  ) async {
    final caja = await abrir(tester, tamano: computadora);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Silla');
    await tocar(tester, 'Llegó');
    expect(find.text('Entra a Existencias'), findsNothing);
    final arroz = caja.compras.cosas.last;
    caja.compras
        .comprar(arroz, cantidad: arroz.cantidad, proveedorId: null)
        .ignore();
    await tester.pumpAndSettle();

    await tester.tap(llego);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Lo comprado cambió mientras usted lo veía'),
      findsOneWidget,
    );
    expect(find.text('Entra a Existencias'), findsOneWidget);
    expect(api.cerrados, isEmpty);

    await tester.tap(llego);
    await tester.pumpAndSettle();
    expect(find.text('Llegó todo'), findsOneWidget);
  });

  testWidgets('sin conexión lo dice y se puede repetir', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Silla');
    await tocar(tester, 'Llegó');
    api.pierdeRespuestas = true;
    await tester.tap(llego);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Esto necesita internet. Revise la conexión e intente de nuevo.',
      ),
      findsOneWidget,
    );
    expect(find.text('1 × Silla'), findsOneWidget);
    api.pierdeRespuestas = false;

    await tester.tap(llego);
    await tester.pumpAndSettle();
    expect(find.text('Llegó todo'), findsOneWidget);
    expect(api.cerrados, hasLength(1));
  });

  testWidgets('lo cancelado y lo que ya estaba se distinguen', (tester) async {
    api.anotados = [
      encargo('e1', 'Silla', EstadoDeLinea.pendiente),
      encargo('e2', 'Lámpara', EstadoDeLinea.pendiente),
    ];
    await abrir(tester, tamano: computadora);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Silla');
    await marcar(tester, 'Lámpara');
    api.anotados = [
      encargo('e1', 'Silla', EstadoDeLinea.cancelado),
      encargo('e2', 'Lámpara', EstadoDeLinea.tienda),
    ];
    await tocar(tester, 'Llegó');

    expect(find.text('Producto por completar'), findsOneWidget);
    expect(find.text('Ya estaba en la tienda'), findsOneWidget);
    expect(find.text('No entra otra vez'), findsOneWidget);
    expect(find.text('Apartado para Clientes'), findsNothing);
  });

  testWidgets('con Encargos apagada no se nombran', (tester) async {
    api
      ..encendidas = {Funcion.compras}
      ..anotados = [];
    await abrir(tester);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Arroz 10 lb');
    await tocar(tester, 'Llegó');
    expect(
      find.text('Al tocar Llegó, todo entra a Existencias.'),
      findsOneWidget,
    );
    await tester.tap(llego);
    await tester.pumpAndSettle();
    expect(find.text('Llegó todo. Ya está en Existencias.'), findsOneWidget);
  });

  testWidgets('si otro ya puso el costo, lo dice', (tester) async {
    api
      ..faltanCostos = [
        SinCosto(
          nombre: 'Silla',
          cantidad: Decimal.one,
          deQuien: '',
          fecha: DateTime(2026, 12, 31),
          encargoId: 'e1',
          lineaId: 'l-e1',
        ),
      ]
      ..rechazoDeCosto = 'ya_tiene_costo';
    await abrir(tester);
    await tocar(tester, 'Entradas');
    expect(find.text('31/12/2026 · De un Encargo'), findsOneWidget);
    await tocar(tester, 'Poner costo');
    await tester.enterText(find.widgetWithText(TextField, 'Costo c/u'), '300');
    await tester.pumpAndSettle();
    await tocar(tester, 'Guardar costo');

    expect(
      find.text('Ya le pusieron otro costo en otro dispositivo.'),
      findsOneWidget,
    );
  });

  testWidgets('la compra de un Viaje que otro recibió se marca de nuevo', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await tocar(tester, 'Compras');
    await marcar(tester, 'Arroz 10 lb');
    await tester.runAsync(caja.sincronizar);
    api.conectada = false;
    await marcar(tester, 'Silla');
    await tester.runAsync(pumpEventQueue);
    api.conectada = true;
    await tester.runAsync(() async {
      await api.llego(
        dueno,
        await api.porLlegar(dueno),
        DateTime(2026, 12, 31),
      );
      await caja.sincronizar();
    });
    await tester.pumpAndSettle();

    await tocar(tester, 'Ver');
    expect(
      find.textContaining('El Viaje ya se recibió sin esta compra'),
      findsOneWidget,
    );
    await tocar(tester, 'Marcar de nuevo');
    expect(caja.compras.rechazados, isEmpty);
    expect(find.text('1 de 2 comprado'), findsNWidgets(2));
  });

  testWidgets('un Producto por completar se ve en Compras', (tester) async {
    api.catalogo = [
      Producto(id: 'p1', nombre: 'Silla', precio: d('342'), porCompletar: true),
    ];
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Productos');

    expect(find.text('Producto por completar · Sin Proveedor'), findsOneWidget);
  });

  testWidgets('el costo de lo apartado lo ve el Dueño y no el Cajero', (
    tester,
  ) async {
    api.anotados = [
      Encargo(
        id: 'e1',
        clienteId: 'c1',
        anotadoEn: DateTime.utc(2026, 12, 30),
        lineas: [
          LineaDeEncargo(
            id: 'l1',
            descripcion: 'Silla',
            cantidad: Decimal.one,
            precio: d('342'),
            costo: d('300.25'),
            estado: EstadoDeLinea.tienda,
          ),
        ],
      ),
    ];
    final caja = await abrir(tester);
    await tocar(tester, 'Silla · falta Q342.00');
    expect(find.text('Costo Q300.25 c/u'), findsOneWidget);

    caja.salir();
    await tester.pumpAndSettle();
    await tocar(tester, 'Luis');
    await tocar(tester, 'Silla · falta Q342.00');
    expect(find.textContaining('300.25'), findsNothing);
  });
}
