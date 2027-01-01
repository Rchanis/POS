import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/pantallas/con_panel.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

void main() {
  late ApiFalsa api;

  setUp(() => api = ApiFalsa());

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

  Finder interruptor(String funcion) => find.descendant(
    of: find.byKey(ValueKey('funcion-$funcion')),
    matching: find.byType(Switch),
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre, lo apagado no aparece en el menú', (tester) async {
      final caja = await abrir(tester, dueno, tamano);
      expect(find.text('Encargos'), findsNothing);
      expect(find.text('Compras'), findsNothing);

      api.encendidas = {Funcion.encargos, Funcion.compras};
      await caja.sincronizar();
      await tester.pumpAndSettle();

      expect(find.text('Encargos'), findsOneWidget);
      expect(find.text('Compras'), findsOneWidget);
    });

    testWidgets('en $nombre, el Dueño enciende Encargos y aparece', (
      tester,
    ) async {
      await abrir(tester, dueno, tamano);
      await tester.tap(find.text('Configuración'));
      await tester.pumpAndSettle();

      await tester.tap(interruptor('encargos'));
      await tester.pumpAndSettle();

      expect(api.encendidas, {Funcion.encargos});
      expect(find.text('Encargos'), findsNWidgets(2)); // menú y configuración
    });
  }

  testWidgets('el menú va arriba en computadora y abajo en celular', (
    tester,
  ) async {
    api.encendidas = {Funcion.encargos};
    await abrir(tester, dueno, computadora);
    expect(tester.getCenter(find.text('Encargos')).dy, lessThan(60));

    tester.view.physicalSize = celular;
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Encargos')).dy, greaterThan(780));
  });

  testWidgets('el Cajero no ve Configuración ni Compras', (tester) async {
    api.encendidas = {Funcion.encargos, Funcion.compras};
    await abrir(tester, cajero, computadora);

    expect(find.text('Encargos'), findsOneWidget);
    expect(find.text('Compras'), findsNothing);
    expect(find.text('Configuración'), findsNothing);
  });

  testWidgets('si apagan la Función que está abierta, regresa a Inicio', (
    tester,
  ) async {
    api.encendidas = {Funcion.encargos};
    final caja = await abrir(tester, cajero, celular);
    await tester.tap(find.text('Encargos'));
    await tester.pumpAndSettle();
    expect(find.text('No hay Encargos aquí.'), findsOneWidget);

    api.encendidas = {};
    await caja.sincronizar();
    await tester.pumpAndSettle();

    expect(find.text('No hay Encargos aquí.'), findsNothing);
    expect(find.text('Hola, Luis'), findsOneWidget);
  });

  testWidgets('Códigos del proveedor pide Compras encendida', (tester) async {
    await abrir(tester, dueno, celular);
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();

    final codigos = interruptor('codigosDelProveedor');
    expect(tester.widget<Switch>(codigos).onChanged, isNull);
    expect(find.text('Necesita Compras encendida.'), findsOneWidget);

    await tester.tap(interruptor('compras'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(codigos).onChanged, isNotNull);
  });

  testWidgets('muestra en una línea por qué no se puede apagar', (
    tester,
  ) async {
    api.encendidas = {Funcion.encargos, Funcion.compras};
    api.motivos = {
      Funcion.encargos: const Motivo('encargos_abiertos', 3),
      Funcion.compras: const Motivo('cosas_compradas', 1),
    };
    await abrir(tester, dueno, computadora);
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No se puede apagar: hay 3 Encargos abiertos. Entréguelos o cancélelos primero.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'No se puede apagar: el Viaje tiene 1 cosa comprada. Toque Llegó primero.',
      ),
      findsOneWidget,
    );
    expect(tester.widget<Switch>(interruptor('encargos')).onChanged, isNull);
  });

  testWidgets('si el servidor no deja apagarla, sigue encendida y lo dice', (
    tester,
  ) async {
    api.encendidas = {Funcion.encargos};
    await abrir(tester, dueno, celular);
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    api.rechazo = 'no_se_puede_apagar';
    api.motivos = {Funcion.encargos: const Motivo('encargos_abiertos', 1)};

    await tester.tap(interruptor('encargos'));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(interruptor('encargos')).value, isTrue);
    expect(find.textContaining('hay 1 Encargo abierto'), findsOneWidget);
  });

  testWidgets('si se va la red al cambiar, no muestra un dato viejo', (
    tester,
  ) async {
    await abrir(tester, dueno, celular);
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    api.conectada = false;

    await tester.tap(interruptor('encargos'));
    await tester.pumpAndSettle();

    expect(find.byType(Switch), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('sin conexión, Configuración dice que necesita internet', (
    tester,
  ) async {
    final caja = await abrir(tester, dueno, celular);
    api.conectada = false;
    await caja.sincronizar();
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin conexión.'), findsOneWidget);

    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();
    expect(find.textContaining('necesita internet'), findsOneWidget);

    api.conectada = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(3));
  });

  testWidgets('el panel va al lado en computadora y encima en celular', (
    tester,
  ) async {
    Future<void> mostrar(Size tamano, {required bool abierto}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = tamano;
      await tester.pumpWidget(
        MaterialApp(
          home: PantallaConPanel(
            contenido: const Text('lista'),
            panel: const Text('detalle'),
            panelAbierto: abierto,
          ),
        ),
      );
    }

    addTearDown(tester.view.reset);
    await mostrar(computadora, abierto: false);
    expect(
      tester.getTopLeft(find.text('detalle')).dx,
      greaterThan(tester.getTopLeft(find.text('lista')).dx),
    );

    await mostrar(celular, abierto: false);
    expect(find.text('detalle'), findsNothing);

    await mostrar(celular, abierto: true);
    expect(find.text('detalle'), findsOneWidget);
    expect(find.text('lista'), findsNothing);
  });
}
