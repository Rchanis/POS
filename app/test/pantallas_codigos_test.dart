import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/pantallas/codigo_del_proveedor.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

void main() {
  late ApiFalsa api;
  late List<String> copiados;

  LineaDeEncargo linea(
    String id,
    String que, {
    String? productoId,
    List<CodigoEnProveedor> codigos = const [],
  }) => LineaDeEncargo(
    id: id,
    descripcion: que,
    productoId: productoId,
    cantidad: Decimal.one,
    precio: Decimal.fromInt(342),
    codigos: codigos,
  );

  setUp(() {
    copiados = [];
    api = ApiFalsa()
      ..encendidas = {...Funcion.values}
      ..catalogo = [
        for (final (id, nombre) in [('p1', 'Aceite'), ('p2', 'Café')])
          Producto(id: id, nombre: nombre, precio: Decimal.fromInt(81)),
      ]
      ..susProveedores = [
        const Proveedor(id: 'my', nombre: 'Mayoreo'),
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [
        for (final (id, habitual) in [('ps', true), ('pb', false)])
          ProveedorDeProducto(
            productoId: 'p1',
            proveedorId: id,
            habitual: habitual,
          ),
      ]
      ..minimos = {'p1': Decimal.fromInt(4)}
      ..codigos = {
        'p1': const [CodigoEnProveedor('ps', '0012345')],
      }
      ..anotados = [
        Encargo(
          id: 'e1',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            linea(
              'l1',
              'Silla',
              codigos: const [CodigoEnProveedor('my', 'S-007')],
            ),
            linea('l2', 'Aceite', productoId: 'p1'),
          ],
        ),
      ];
  });

  Future<Caja> abrir(
    WidgetTester tester, {
    Usuario usuario = dueno,
    Size tamano = celular,
    required String pantalla,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (llamada) async {
        if (llamada.method == 'Clipboard.setData') {
          copiados.add((llamada.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    final base = BaseLocalSqlite.enMemoria();
    addTearDown(base.cerrar);
    final caja = Caja(api: api, base: base);
    await tester.pumpWidget(App(caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text(usuario.nombre));
    await tester.pumpAndSettle();
    await tester.tap(find.text(pantalla));
    await tester.pumpAndSettle();
    return caja;
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> escribir(WidgetTester tester, String campo, String texto) async {
    await tester.ensureVisible(find.widgetWithText(TextField, campo));
    await tester.enterText(find.widgetWithText(TextField, campo), texto);
    await tester.pumpAndSettle();
  }

  Finder codigo(String texto) => find.byWidgetPredicate(
    (w) => w is CodigoDelProveedor && w.codigo == texto,
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre la lista lo muestra y lo copia sin marcar nada', (
      tester,
    ) async {
      await abrir(tester, tamano: tamano, pantalla: 'Compras');
      api.conectada = false;
      expect(codigo('S-007'), findsOneWidget);
      expect(codigo('0012345'), findsWidgets);

      await tester.ensureVisible(codigo('0012345').first);
      await tester.pumpAndSettle();
      final antes = tester.getSize(codigo('0012345').first);
      await tester.tap(codigo('0012345').first);
      await tester.pump();

      expect(copiados, ['0012345']);
      expect(find.textContaining('Copiado'), findsOneWidget);
      expect(tester.getSize(codigo('0012345').first), antes);
      await tester.pump(const Duration(seconds: 4));
      expect(find.textContaining('Copiado'), findsNothing);
      expect(api.porLaRuta, isEmpty);
    });
  }

  for (final encendida in [true, false]) {
    testWidgets(
      'la Revisión de precios ${encendida ? 'lo muestra y lo copia' : 'no lo muestra con la Función apagada'}',
      (tester) async {
        if (!encendida) api.encendidas.remove(Funcion.codigosDelProveedor);
        final caja = await abrir(
          tester,
          tamano: computadora,
          pantalla: 'Compras',
        );
        for (final cosa in [...caja.compras.cosas]) {
          await caja.compras.comprar(
            cosa,
            cantidad: cosa.cantidad,
            proveedorId: cosa.proveedorId,
          );
        }
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Revisar precios').first);
        await tester.pumpAndSettle();
        expect(find.text('1 × Silla'), findsOneWidget);

        if (!encendida) {
          expect(find.byType(CodigoDelProveedor), findsNothing);
          return;
        }
        await tester.tap(codigo('S-007'));
        await tester.pump();
        expect(copiados, ['S-007']);
        expect(codigo('0012345'), findsWidgets);
        await tester.pump(const Duration(seconds: 4));
      },
    );
  }

  testWidgets('elegir otro Proveedor muestra el suyo, propone y guarda', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Compras');
    await tester.scrollUntilVisible(
      find.text('8 × Aceite'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('8 × Aceite'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar código'), findsOneWidget);

    // No se parece a ninguno: no hay nada que proponer.
    await tocar(tester, 'Mayoreo');
    await tocar(tester, 'Agregar código');
    expect(find.textContaining('Es el mismo de'), findsNothing);
    await tocar(tester, 'Cerrar');

    await tocar(tester, 'PriceSmart empresas');
    await tocar(tester, 'Agregar código');
    expect(find.text('Código en PriceSmart empresas'), findsOneWidget);
    expect(
      find.text('Es el mismo de PriceSmart socio. Cámbielo si aquí es otro.'),
      findsOneWidget,
    );
    expect(api.codigos['p1']!.length, 1); // todavía no está guardado

    await escribir(tester, 'Código', '0099');
    expect(find.textContaining('Es el mismo de'), findsNothing);
    await tocar(tester, 'Guardar código');
    expect(api.codigos['p1']!.last, const CodigoEnProveedor('pb', '0099'));
    expect(codigo('0099'), findsOneWidget); // en la hoja de la cosa
  });

  testWidgets(
    'en Productos avisa si otro ya tiene el código, y deja guardarlo',
    (tester) async {
      api.codigos = {
        ...api.codigos,
        'p2': const [CodigoEnProveedor('ps', '0777')],
      };
      await abrir(tester, pantalla: 'Compras');
      await tocar(tester, 'Productos');
      await tocar(tester, 'Aceite');
      await tocar(tester, 'Cambiar código');

      await escribir(tester, 'Código', '0777');
      expect(
        find.textContaining('Café ya tiene este código en este Proveedor'),
        findsOneWidget,
      );
      await tocar(tester, 'Guardar código');
      expect(codigo('0777'), findsOneWidget);

      await tocar(tester, 'Cambiar código');
      await escribir(tester, 'Código', ' ');
      await tocar(tester, 'Quitar código');
      expect(api.codigos['p1'], isEmpty);
    },
  );

  testWidgets('sin conexión dice que guardar el código necesita internet', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Compras');
    await tocar(tester, 'Productos');
    await tocar(tester, 'Aceite');
    await tocar(tester, 'Cambiar código');
    api.conectada = false;
    await escribir(tester, 'Código', '1');
    await tocar(tester, 'Guardar código');
    expect(find.textContaining('Esto necesita internet'), findsOneWidget);
    expect(find.text('Guardar código'), findsOneWidget);
  });

  testWidgets('el Encargo muestra el de cada cosa y de quién es', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Encargos');
    await tocar(tester, 'Marta Pérez');

    expect(
      find.textContaining('Código en Mayoreo S-007', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Código en PriceSmart socio 0012345',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await tester.tap(codigo('S-007'));
    await tester.pump();
    expect(copiados, ['S-007']);
  });

  testWidgets('se anota algo descrito con su código y de quién es', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Encargos');
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, 'Cliente', 'marta');
    await tocar(tester, 'Marta Pérez');
    await escribir(tester, '¿Qué quiere?', 'Licuadora');
    await escribir(tester, 'Precio al Cliente c/u', '400');
    bool sePuede() => tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Guardar Encargo'),
        )
        .enabled;
    expect(sePuede(), isTrue); // el código es opcional
    await escribir(tester, 'Código del proveedor (opcional)', ' 00042 ');
    expect(sePuede(), isFalse); // falta de quién es
    await tocar(tester, 'PriceSmart socio');
    await tocar(tester, 'Guardar Encargo');

    expect(api.anotados.first.lineas.single.codigos, [
      const CodigoEnProveedor('ps', '00042'),
    ]);
  });

  testWidgets('al encargar, el código encuentra el Producto', (tester) async {
    await abrir(tester, pantalla: 'Encargos');
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, '¿Qué quiere?', '0012345');
    await tocar(tester, 'Aceite');
    // El código de un Producto se pone en el Producto.
    expect(find.text('Código del proveedor (opcional)'), findsNothing);
  });

  testWidgets('Buscar encuentra por código sin señal y dice cuál', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Buscar');
    api.conectada = false;
    await tester.enterText(find.byType(TextField), '0012345');
    await tester.pumpAndSettle();
    expect(find.text('Buscar Producto o código'), findsOneWidget);
    expect(find.text('Aceite'), findsOneWidget);
    expect(find.text('Café'), findsNothing);
    expect(find.text('Código en PriceSmart socio: 0012345'), findsOneWidget);
  });

  for (final (quien, usuario, funciones) in [
    ('el Cajero', cajero, {...Funcion.values}),
    (
      'el Dueño con la Función apagada',
      dueno,
      {Funcion.encargos, Funcion.compras},
    ),
  ]) {
    testWidgets('$quien no encuentra ningún código', (tester) async {
      api.encendidas = funciones;
      await abrir(tester, usuario: usuario, pantalla: 'Buscar');
      expect(find.text('Buscar Producto'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '0012345');
      await tester.pumpAndSettle();
      expect(find.text('Aceite'), findsNothing);

      void nada() {
        expect(find.byType(CodigoDelProveedor), findsNothing);
        expect(
          find.textContaining(RegExp('[Cc]ódigo'), findRichText: true),
          findsNothing,
        );
      }

      await tocar(tester, 'Encargos');
      await tocar(tester, 'Marta Pérez');
      nada();
      await tocar(tester, 'Volver');
      await tocar(tester, 'Nuevo Encargo');
      await escribir(tester, '¿Qué quiere?', 'Licuadora');
      nada();
      await tocar(tester, 'Cerrar');
      if (usuario.esDueno) {
        await tocar(tester, 'Compras');
        nada();
        await tester.tap(find.text('8 × Aceite'));
        await tester.pumpAndSettle();
        nada();
        await tocar(tester, 'Cerrar');
        await tocar(tester, 'Productos');
        await tocar(tester, 'Aceite');
        nada();
      }
    });
  }
}
