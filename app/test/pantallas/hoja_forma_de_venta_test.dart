import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/catalogo/producto.dart';
import 'package:pos/dominio/dinero.dart';
import 'package:pos/dominio/medidas.dart';
import 'package:pos/l10n/textos.dart';
import 'package:pos/pantallas/hoja_forma_de_venta.dart';

/// Ticket 13: prueba de widget de la hoja con el cambio Cantidad / Monto.
void main() {
  final clavo = Producto(id: 'clavo', nombre: 'Clavo 2"', unidadBase: Unidades.porCodigo('lb')!, precio: const Dinero(2800));
  final tubo = Producto(
    id: 'tubo',
    nombre: 'Tubo PVC',
    unidadBase: Unidades.porCodigo('m')!,
    precio: const Dinero(1200),
    presentaciones: [
      Presentacion(id: 'p6', nombre: 'Pieza de 6 m', unidad: Unidades.porCodigo('pza')!, equivalencia: 6, precio: const Dinero(7000)),
    ],
  );

  Future<List<SeleccionDeForma>> abrir(WidgetTester tester, Producto producto) async {
    final elegidas = <SeleccionDeForma>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: Textos.localizationsDelegates,
      supportedLocales: Textos.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: HojaFormaDeVenta(producto: producto, alConfirmar: elegidas.add))),
    ));
    return elegidas;
  }

  Future<void> teclear(WidgetTester tester, String texto) async {
    for (final tecla in texto.split('')) {
      await tester.tap(find.byKey(Key('tecla-$tecla')));
      await tester.pump();
    }
  }

  String texto(WidgetTester tester, String llave) => tester.widget<Text>(find.byKey(Key(llave))).data!;

  testWidgets('"Q20 de clavo" en modo Monto calcula 0.714 lb y cobra Q20', (tester) async {
    final elegidas = await abrir(tester, clavo);

    await tester.tap(find.byKey(const Key('modo-monto')));
    await tester.pump();
    await teclear(tester, '20');

    expect(texto(tester, 'valor'), 'Q20');
    expect(texto(tester, 'resultado'), '= 0.714 lb');
    await tester.tap(find.byKey(const Key('agregar')));
    expect(elegidas.single.monto, const Dinero(2000));
    expect(elegidas.single.cantidad, isNull);
  });

  testWidgets('en modo Cantidad muestra el total y acepta solo 3 decimales en libras', (tester) async {
    final elegidas = await abrir(tester, clavo);

    await teclear(tester, '1.2505');

    expect(texto(tester, 'valor'), '1.250 lb');
    expect(texto(tester, 'resultado'), '= Q35.00');
    await tester.tap(find.byKey(const Key('agregar')));
    expect(elegidas.single.cantidad, const Cantidad(1250));
  });

  testWidgets('cambiar de Cantidad a Monto borra lo escrito', (tester) async {
    await abrir(tester, clavo);
    await teclear(tester, '3');

    await tester.tap(find.byKey(const Key('modo-monto')));
    await tester.pump();

    expect(texto(tester, 'valor'), 'Q0');
  });

  testWidgets('muestra las formas de venta con su precio y una pieza no acepta decimales ni Monto', (tester) async {
    final elegidas = await abrir(tester, tubo);

    expect(find.text('Por metro · Q12.00'), findsOneWidget);
    expect(find.text('Pieza de 6 m · Q70.00'), findsOneWidget);
    expect(find.byKey(const Key('modo-monto')), findsOneWidget);

    await tester.tap(find.byKey(const Key('forma-1')));
    await tester.pump();

    expect(find.byKey(const Key('modo-monto')), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('tecla-.'))).onPressed, isNull);
    await teclear(tester, '2');
    expect(texto(tester, 'resultado'), '= Q140.00');
    await tester.tap(find.byKey(const Key('agregar')));
    expect(elegidas.single.forma.presentacion!.id, 'p6');
    expect(elegidas.single.cantidad, Cantidad.entera(2));
  });

  testWidgets('sin Cantidad no deja agregar', (tester) async {
    await abrir(tester, clavo);

    expect(tester.widget<FilledButton>(find.byKey(const Key('agregar'))).onPressed, isNull);
  });
}
