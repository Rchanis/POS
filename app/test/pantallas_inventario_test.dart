import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

void main() {
  late ApiFalsa api;

  setUp(
    () => api = ApiFalsa()
      ..susProveedores = [
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [
        ProveedorDeProducto(
          productoId: 'p1',
          proveedorId: 'pb',
          habitual: true,
          ultimoPrecio: Decimal.parse('48'),
          ultimoPrecioFecha: DateTime(2026, 12, 20),
        ),
        ProveedorDeProducto(
          productoId: 'p1',
          proveedorId: 'ps',
          habitual: false,
          ultimoPrecio: Decimal.parse('49.95'),
          ultimoPrecioFecha: DateTime(2026, 12, 21),
        ),
      ],
  );

  Future<Caja> abrir(WidgetTester tester, Usuario usuario, Size tamano) async {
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
    await tester.ensureVisible(find.text(texto).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).first);
    await tester.pumpAndSettle();
  }

  Finder campo(String etiqueta) => find.widgetWithText(TextField, etiqueta);

  Future<void> agregarArroz(WidgetTester tester) async {
    await tester.enterText(campo('Buscar Producto'), 'arroz');
    await tester.pumpAndSettle();
    await tocar(tester, 'Arroz 10 lb');
    await tester.enterText(campo('Cantidad'), '12');
    await tester.enterText(campo('Costo c/u'), '48.50');
    await tester.pumpAndSettle();
  }

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre, con Compras apagada se escribe de quién viene', (
      tester,
    ) async {
      await abrir(tester, dueno, tamano);
      await tocar(tester, 'Entradas');
      await tocar(tester, 'Nueva Entrada');
      expect(find.text('PriceSmart socio'), findsNothing);

      await tester.enterText(campo('¿De quién viene? (opcional)'), 'Don Chepe');
      await agregarArroz(tester);
      expect(find.text('Q582.00'), findsOneWidget);
      await tocar(tester, 'Guardar Entrada');

      final guardada = api.registradas.single;
      expect(guardada.deQuien, 'Don Chepe');
      expect(api.proveedorDe[guardada.id], isNull);
      expect(find.text('Don Chepe'), findsWidgets);
    });

    testWidgets('en $nombre, con Compras encendida se elige al Proveedor', (
      tester,
    ) async {
      api.encendidas = {Funcion.compras};
      await abrir(tester, dueno, tamano);
      await tocar(tester, 'Entradas');
      await tocar(tester, 'Nueva Entrada');
      expect(campo('¿De quién viene? (opcional)'), findsNothing);

      await tocar(tester, 'PriceSmart socio');
      await agregarArroz(tester);
      expect(
        find.text('Último precio aquí: Q49.95, 21/12/2026'),
        findsOneWidget,
      );
      await tocar(tester, 'Guardar Entrada');

      expect(api.proveedorDe[api.registradas.single.id], 'ps');
    });

    testWidgets('en $nombre, un Producto muestra el precio en cada Proveedor', (
      tester,
    ) async {
      api.encendidas = {Funcion.compras};
      await abrir(tester, dueno, tamano);
      await tocar(tester, 'Compras');
      await tocar(tester, 'Productos');
      await tocar(tester, 'Arroz 10 lb');

      expect(find.text('Q48.00'), findsWidgets);
      expect(find.text('Q49.95'), findsOneWidget);
      await tocar(tester, 'Hacer habitual');

      expect(api.deProductos.singleWhere((p) => p.habitual).proveedorId, 'ps');
    });
  }

  testWidgets('agrega otro Proveedor a un Producto', (tester) async {
    api
      ..encendidas = {Funcion.compras}
      ..deProductos = [];
    await abrir(tester, dueno, celular);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Productos');
    expect(find.text('Sin Proveedor'), findsOneWidget);
    await tocar(tester, 'Arroz 10 lb');

    await tocar(tester, 'PriceSmart empresas');
    await tocar(tester, 'PriceSmart socio');

    expect(find.text('Sin precio'), findsNWidgets(2));
    expect(find.text('Habitual'), findsOneWidget);
    expect(find.text('Agregar Proveedor'), findsNothing);
  });

  testWidgets('crea y corrige un Proveedor con teléfono y nota', (
    tester,
  ) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester, dueno, celular);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Proveedores');
    await tocar(tester, 'Nuevo Proveedor');
    await tester.enterText(campo('Nombre'), 'Mayoreo zona 4');
    await tester.enterText(campo('Teléfono (opcional)'), '2222-0000');
    await tester.enterText(campo('Nota (opcional)'), 'Cierra a las 4');
    await tester.pumpAndSettle();
    await tocar(tester, 'Guardar');
    expect(find.text('2222-0000 · Cierra a las 4'), findsOneWidget);

    await tocar(tester, 'Mayoreo zona 4');
    await tester.enterText(campo('Nombre'), 'Mayoreo zona 12');
    await tester.pumpAndSettle();
    await tocar(tester, 'Guardar');

    expect(find.text('Mayoreo zona 12'), findsOneWidget);
    expect(find.text('Mayoreo zona 4'), findsNothing);
  });

  testWidgets('el Cajero no ve Entradas ni Compras', (tester) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester, cajero, computadora);

    expect(find.text('Entradas'), findsNothing);
    expect(find.text('Compras'), findsNothing);
  });

  testWidgets('sin conexión lo dice y no pierde lo escrito', (tester) async {
    await abrir(tester, dueno, celular);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await agregarArroz(tester);
    api.conectada = false;

    await tocar(tester, 'Guardar Entrada');
    expect(find.textContaining('necesita internet'), findsOneWidget);
    expect(find.text('48.50'), findsOneWidget);

    await tocar(tester, 'Inicio');
    await tocar(tester, 'Entradas');
    expect(find.textContaining('necesita internet'), findsWidgets);
    api.conectada = true;
    await tester.pump(const Duration(seconds: 5)); // se va el aviso
    await tocar(tester, 'Reintentar');
    await tocar(tester, 'Seguir con la Entrada');
    await tocar(tester, 'Guardar Entrada');

    expect(api.registradas.single.total, Decimal.parse('582'));
  });

  testWidgets('sin conexión, Compras dice que necesita internet', (
    tester,
  ) async {
    api.encendidas = {Funcion.compras};
    final caja = await abrir(tester, dueno, computadora);
    api.conectada = false;
    await caja.sincronizar();
    await tocar(tester, 'Compras');
    await tocar(tester, 'Proveedores');

    expect(find.textContaining('necesita internet'), findsOneWidget);
  });

  testWidgets('el buscador de la Entrada no distingue tildes', (tester) async {
    api.catalogo = [
      Producto(id: 'p9', nombre: 'Azúcar', precio: Decimal.parse('9')),
    ];
    await abrir(tester, dueno, celular);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await tester.enterText(
      find.byKey(const ValueKey('buscar-producto')),
      'azucar',
    );
    await tester.pumpAndSettle();

    expect(find.text('Azúcar'), findsOneWidget);
  });

  testWidgets('un número que no sirve se dice y no deja guardar', (
    tester,
  ) async {
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await agregarArroz(tester);
    await tester.enterText(campo('Costo c/u'), '48,5');
    await tester.pumpAndSettle();

    expect(find.text('No es válido'), findsOneWidget);
    await tocar(tester, 'Guardar Entrada');
    expect(api.registradas, isEmpty);
  });

  testWidgets('si encienden Compras a medias, pide elegir al Proveedor', (
    tester,
  ) async {
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await agregarArroz(tester);
    api
      ..encendidas = {Funcion.compras}
      ..rechazoDeEntrada = 'elija_proveedor';

    await tocar(tester, 'Guardar Entrada');

    expect(find.textContaining('elija al Proveedor'), findsOneWidget);
    expect(find.text('PriceSmart socio'), findsOneWidget);
    expect(find.text('48.50'), findsOneWidget);
  });

  testWidgets('volver a la Entrada mientras se guarda no deja cambiarla', (
    tester,
  ) async {
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await agregarArroz(tester);
    final respuesta = Completer<void>();
    api.demoraAlGuardar = respuesta.future;
    await tocar(tester, 'Guardar Entrada');

    await tocar(tester, 'Inicio');
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Seguir con la Entrada');
    for (final boton in ['Guardar Entrada', 'Descartar']) {
      final tipo = find.ancestor(
        of: find.text(boton),
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      expect(tester.widget<ButtonStyleButton>(tipo).onPressed, isNull);
    }
    respuesta.complete();
    await tester.pumpAndSettle();

    expect(find.text('Nueva Entrada'), findsOneWidget); // ya no hay borrador
    expect(find.text('Q582.00'), findsOneWidget); // y está en la lista
    expect(api.registradas, hasLength(1));
  });

  testWidgets('mientras se guarda, el teclado no cambia la Entrada', (
    tester,
  ) async {
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');
    await agregarArroz(tester);
    await tester.showKeyboard(campo('Costo c/u'));
    final respuesta = Completer<void>();
    api.demoraAlGuardar = respuesta.future;
    await tocar(tester, 'Guardar Entrada');

    expect(tester.testTextInput.hasAnyClients, isFalse);
    respuesta.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('mientras se guarda un Proveedor no se abre otra cosa', (
    tester,
  ) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Proveedores');
    await tocar(tester, 'Nuevo Proveedor');
    await tester.enterText(campo('Nombre'), 'Mayoreo');
    await tester.pumpAndSettle();
    final respuesta = Completer<void>();
    api.demoraAlGuardar = respuesta.future;
    await tocar(tester, 'Guardar');

    for (final otra in ['PriceSmart socio', 'Productos']) {
      await tester.tap(find.text(otra), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Mayoreo'), findsOneWidget);
    }
    respuesta.complete();
    await tester.pumpAndSettle();

    expect(
      find.text('Toque un Proveedor para ver sus datos y sus precios.'),
      findsOneWidget,
    );
    await tocar(tester, 'Productos');
    await tocar(tester, 'Arroz 10 lb');
    expect(find.text('Mayoreo'), findsOneWidget);
  });

  testWidgets('si apagan Compras en otro dispositivo, Entradas sigue', (
    tester,
  ) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester, dueno, computadora);
    api.encendidas = {};

    await tocar(tester, 'Entradas');
    await tocar(tester, 'Nueva Entrada');

    expect(campo('¿De quién viene? (opcional)'), findsOneWidget);
    expect(find.text('Compras'), findsNothing);
  });

  testWidgets('Tab recorre el panel sin saltar a la lista', (tester) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester, dueno, computadora);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Proveedores');
    await tocar(tester, 'Nuevo Proveedor');
    await tester.tap(campo('Nombre'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final telefono = find.descendant(
      of: campo('Teléfono (opcional)'),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(telefono).focusNode.hasFocus, isTrue);
  });
}
