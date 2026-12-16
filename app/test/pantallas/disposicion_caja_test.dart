import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/l10n/textos.dart';
import 'package:pos/pantallas/disposicion_caja.dart';

/// Ticket 16: la Venta en curso va a la derecha en tablet y compu, y en una barra abajo en celular.
void main() {
  Future<void> mostrar(WidgetTester tester, Size tamano, {int lineas = 3}) async {
    tester.view.physicalSize = tamano;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: Textos.localizationsDelegates,
      supportedLocales: Textos.supportedLocales,
      home: Scaffold(
        body: DisposicionCaja(
          catalogo: const Text('catálogo'),
          ventaEnCurso: const Text('venta en curso'),
          lineas: lineas,
          total: const Dinero(19700),
          alCobrar: () {},
          alAbrirVenta: () {},
        ),
      ),
    ));
  }

  testWidgets('en celular la Venta en curso es una barra abajo', (tester) async {
    await mostrar(tester, const Size(390, 800));

    expect(find.text('3 líneas · Q197.00'), findsOneWidget);
    expect(find.text('Cobrar'), findsOneWidget);
    expect(find.text('venta en curso'), findsNothing);
    final barra = tester.getRect(find.byKey(const Key('barra-venta')));
    expect(barra.bottom, 800);
  });

  testWidgets('en tablet y compu la Venta en curso va a la derecha', (tester) async {
    await mostrar(tester, const Size(1280, 800));

    expect(find.byKey(const Key('barra-venta')), findsNothing);
    final panel = tester.getRect(find.byKey(const Key('panel-lateral')));
    expect(panel.right, 1280);
    expect(tester.getRect(find.text('catálogo')).left, lessThan(panel.left));
  });

  testWidgets('el corte entre los dos es a 720 de ancho', (tester) async {
    await mostrar(tester, const Size(719, 800));
    expect(find.byKey(const Key('barra-venta')), findsOneWidget);

    await mostrar(tester, const Size(720, 800));
    expect(find.byKey(const Key('panel-lateral')), findsOneWidget);
  });

  testWidgets('una línea se dice en singular y sin líneas no se cobra', (tester) async {
    await mostrar(tester, const Size(390, 800), lineas: 1);
    expect(find.text('1 línea · Q197.00'), findsOneWidget);

    await mostrar(tester, const Size(390, 800), lineas: 0);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
}
