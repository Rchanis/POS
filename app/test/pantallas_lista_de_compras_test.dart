import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;

  Encargo silla(EstadoDeLinea estado) => Encargo(
    id: 'e1',
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: [
      LineaDeEncargo(
        id: 'l1',
        descripcion: 'Silla',
        cantidad: Decimal.one,
        precio: d('342'),
        costoEstimado: d('285'),
        estado: estado,
      ),
    ],
  );

  setUp(
    () => api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..catalogo = [
        Producto(id: 'p1', nombre: 'Aceite', precio: d('81')),
        Producto(id: 'p2', nombre: 'Café', precio: d('150')),
      ]
      ..susProveedores = [
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [
        ProveedorDeProducto(
          productoId: 'p1',
          proveedorId: 'ps',
          habitual: true,
          ultimoPrecio: d('66.95'),
          ultimoPrecioFecha: DateTime(2026, 12, 20),
        ),
      ]
      ..loQueHay = [Existencias(productoId: 'p1', cantidad: d('2'))]
      ..minimos = {'p1': d('4')}
      ..anotados = [silla(EstadoDeLinea.pendiente)],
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

  Future<void> escribir(WidgetTester tester, String campo, String texto) async {
    await tester.enterText(find.widgetWithText(TextField, campo), texto);
    await tester.pumpAndSettle();
  }

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre se marca con un toque y se quita con otro', (
      tester,
    ) async {
      await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      expect(find.text('6 × Aceite'), findsOneWidget);
      expect(find.text('1 × Silla'), findsOneWidget);
      expect(
        find.text('Para Marta Pérez, que paga Q342.00 c/u'),
        findsOneWidget,
      );
      expect(find.text('Sin Proveedor'), findsOneWidget);
      expect(find.text('0 de 1 comprado'), findsNWidgets(2));

      await marcar(tester, 'Silla');
      expect(find.text('1 de 1 comprado'), findsOneWidget);
      expect(find.text('1 de 2 comprado'), findsOneWidget);
      await tocar(tester, 'Encargos');
      expect(find.text('Viene en camino'), findsWidgets);

      await tocar(tester, 'Compras');
      await marcar(tester, 'Silla');
      expect(find.text('0 de 1 comprado'), findsNWidgets(2));
      await tocar(tester, 'Encargos');
      expect(find.text('Por comprar'), findsWidgets);
    });

    testWidgets('en $nombre se compra con precio, Cantidad y otro Proveedor', (
      tester,
    ) async {
      await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      await tocar(tester, '6 × Aceite');
      expect(
        find.text('Último precio: PriceSmart socio Q66.95'),
        findsOneWidget,
      );
      await tocar(tester, 'PriceSmart empresas');
      await escribir(tester, 'Cantidad', '5');
      await escribir(tester, 'Precio c/u (opcional)', '64.50');
      await tocar(tester, 'Comprado');

      expect(find.text('5 × Aceite'), findsOneWidget);
      expect(find.text('PriceSmart empresas'), findsOneWidget);
      expect(find.text('Q322.50'), findsOneWidget);
      final marca = api.delViaje[cosaDeLaTienda('p1')]!.marca!;
      expect((marca.proveedorId, marca.precio), ('pb', d('64.50')));
    });
  }

  testWidgets('se mueve y cambia la Cantidad sin marcar', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, '6 × Aceite');
    await tocar(tester, 'PriceSmart empresas');
    await escribir(tester, 'Cantidad', '8');
    await tocar(tester, 'Guardar sin marcar');

    expect(find.text('8 × Aceite'), findsOneWidget);
    expect(find.text('PriceSmart empresas'), findsOneWidget);
    expect(api.delViaje.values.single.comprada, isFalse);
  });

  testWidgets('la Cantidad de un Encargo no se escribe', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, '1 × Silla');

    expect(find.widgetWithText(TextField, 'Cantidad'), findsNothing);
    expect(find.text('Cantidad'), findsOneWidget);
  });

  testWidgets('No había la deja aparte y se puede regresar', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, '1 × Silla');
    await tocar(tester, 'No había');

    expect(find.text('Queda para el próximo Viaje'), findsOneWidget);
    expect(find.byKey(const ValueKey('marcar-Silla')), findsNothing);
    await tocar(tester, 'Regresar a la lista');
    expect(find.byKey(const ValueKey('marcar-Silla')), findsOneWidget);
  });

  testWidgets('se agrega a mano y se quita', (tester) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Agregar algo para la tienda');
    await escribir(tester, 'Buscar Producto', 'cafe');
    await tocar(tester, 'Café');
    expect(find.text('1 × Café'), findsOneWidget);

    await tocar(tester, '1 × Café');
    await tocar(tester, 'Quitar de la lista');
    expect(find.text('1 × Café'), findsNothing);
  });

  testWidgets('con Encargos apagada no se nombran', (tester) async {
    api.encendidas = {Funcion.compras};
    await abrir(tester);
    await tocar(tester, 'Compras');

    expect(find.text('6 × Aceite'), findsOneWidget);
    expect(find.text('1 × Silla'), findsNothing);
    expect(find.textContaining('Encargo'), findsNothing);
  });

  testWidgets('dice si el Encargo se canceló o cambió de precio', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await tocar(tester, 'Compras');
    api.conectada = false;
    await marcar(tester, 'Silla');
    await tester.runAsync(pumpEventQueue);
    await tester.pumpAndSettle();
    expect(find.text('Sin subir'), findsOneWidget);

    api
      ..conectada = true
      ..anotados = [silla(EstadoDeLinea.cancelado)];
    await tester.runAsync(caja.sincronizar);
    await tester.pumpAndSettle();
    expect(find.text('Sin subir'), findsNothing);
    expect(find.text('Encargo cancelado: va a Existencias'), findsOneWidget);

    api.anotados = [silla(EstadoDeLinea.pendiente)];
    await api.cambiarPrecio(dueno, 'e1', 'l1', d('350'), d('342'));
    await tester.runAsync(caja.sincronizar);
    await tester.pumpAndSettle();
    expect(
      find.text('Cambió el precio al Cliente: antes Q342.00, ahora Q350.00'),
      findsOneWidget,
    );
  });

  testWidgets('lo que no subió se ve desde cualquier pantalla', (tester) async {
    final caja = await abrir(tester);
    await tocar(tester, 'Compras');
    api.conectada = false;
    await tocar(tester, '1 × Silla');
    await escribir(tester, 'Precio c/u (opcional)', '300');
    await tocar(tester, 'Comprado');
    await tester.runAsync(pumpEventQueue);
    api
      ..conectada = true
      ..rechazosDeCola = {
        caja.cola.de('lista_de_compras').single.id: 'cambio_mas_nuevo',
      };
    await tester.runAsync(caja.sincronizar);
    await tester.pumpAndSettle();
    await tocar(tester, 'Inicio');

    expect(
      find.text('1 cambio de la Lista de compras no se pudo subir.'),
      findsOneWidget,
    );
    await tocar(tester, 'Ver');
    expect(find.text('Comprado: 1 × Silla · Q300.00 c/u'), findsOneWidget);
    await tocar(tester, 'Marcar de nuevo');
    expect(api.delViaje.values.single.marca!.precio, d('300'));
    expect(caja.compras.rechazados, isEmpty);
    expect(find.text('No se pudieron subir'), findsNothing);
  });

  testWidgets('el Dueño pone el Mínimo y el Producto entra a la lista', (
    tester,
  ) async {
    await abrir(tester);
    await tocar(tester, 'Compras');
    await tocar(tester, 'Productos');
    await tocar(tester, 'Café');
    expect(find.text('Hay 0'), findsOneWidget);
    await escribir(tester, 'Mínimo (opcional)', '3');
    await tocar(tester, 'Guardar Mínimo');
    expect(api.minimos['p2'], d('3'));

    await tocar(tester, 'Comprar');
    expect(find.text('6 × Café'), findsOneWidget);
  });

  testWidgets('el Cajero no tiene Compras', (tester) async {
    await abrir(tester, usuario: cajero);

    expect(find.text('Compras'), findsNothing);
    expect(api.pedidosDeLista, isEmpty);
  });
}
