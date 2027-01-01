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
import 'package:pos/pantallas/mensaje.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;
  late List<Uri> abiertos;

  void comprada(Cosa cosa, {String? precio, String? cantidad}) =>
      api.delViaje[cosa] = LineaDelViaje(
        cosa,
        marca: Marca(
          EstadoEnLista.comprado,
          proveedorId: 'ps',
          cantidad: cantidad == null ? null : d(cantidad),
          precio: precio == null ? null : d(precio),
        ),
        marcaEn: DateTime.utc(2026, 12, 31),
      );

  Encargo encargo(EstadoDeLinea estado) => Encargo(
    id: 'e1',
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: [
      LineaDeEncargo(
        id: 'l1',
        descripcion: 'Silla',
        cantidad: d('2'),
        precio: d('150'),
        costoEstimado: d('124.95'),
        estado: estado,
      ),
    ],
  );

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..catalogo = [Producto(id: 'p1', nombre: 'Aceite', precio: d('81'))]
      ..susProveedores = [const Proveedor(id: 'ps', nombre: 'PriceSmart socio')]
      ..anotados = [encargo(EstadoDeLinea.comprado)];
    comprada(cosaDeEncargo('e1', 'l1'));
    abiertos = [];
    final antes = lanzarEnlace;
    lanzarEnlace = (enlace) async {
      abiertos.add(enlace);
      return true;
    };
    addTearDown(() => lanzarEnlace = antes);
  });

  Future<Caja> abrir(
    WidgetTester tester, {
    Usuario usuario = dueno,
    Size tamano = celular,
    BaseLocal? base,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    if (base == null) {
      base = BaseLocalSqlite.enMemoria();
      addTearDown(base.cerrar);
    }
    final caja = Caja(api: api, base: base);
    await tester.pumpWidget(App(key: UniqueKey(), caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text(usuario.nombre));
    await tester.pumpAndSettle();
    return caja;
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.textContaining(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> revisar(WidgetTester tester) async {
    await tocar(tester, 'Compras');
    await tocar(tester, 'Revisar precios');
  }

  Finder costo(String cosa) => find.byKey(ValueKey('costo-$cosa'));

  Future<void> escribirCosto(
    WidgetTester tester,
    String cosa,
    String precio,
  ) async {
    await tester.enterText(costo(cosa), precio);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> proponer(WidgetTester tester, String precio) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'Precio al Cliente c/u'),
      precio,
    );
    await tester.pumpAndSettle();
  }

  LineaDeEncargo guardada() => api.anotados.single.lineas.single;

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre se escribe lo que costó y se ve qué cambió', (
      tester,
    ) async {
      await abrir(tester, tamano: tamano);
      await tocar(tester, 'Compras');
      expect(find.text('Revisar precios (1)'), findsOneWidget);
      await tocar(tester, 'Revisar precios');
      expect(find.text('2 × Silla'), findsOneWidget);
      expect(find.text('Para Marta Pérez'), findsOneWidget);
      expect(find.text('Falta 1 precio.'), findsOneWidget);
      expect(
        find.text(
          'Falta el precio. Escriba lo que dice el recibo. Antes costó Q124.95.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Gana Q'), findsNothing);

      await escribirCosto(tester, 'Silla', '131');

      expect(find.text('Revisar precios'), findsOneWidget);
      expect(find.textContaining('Falta'), findsNothing);
      expect(
        find.text('Subió Q6.05: antes Q124.95, ahora Q131.00'),
        findsOneWidget,
      );
      expect(find.text('Comparado con el costo estimado.'), findsOneWidget);
      expect(find.text('Precio al Cliente: Q150.00 c/u'), findsOneWidget);
      expect(find.text('Gana Q38.00'), findsOneWidget);
      expect(find.text('Sugerido: Q158.00 c/u'), findsOneWidget);
      expect(find.text('Ganaría Q54.00'), findsOneWidget);
      expect(api.delViaje.values.single.marca!.precio, d('131'));
      expect(api.delViaje.values.single.marca!.proveedorId, 'ps');
      expect(guardada().precio, d('150'), reason: 'nunca es automático');

      await escribirCosto(tester, 'Silla', '160');
      expect(find.text('Pierde Q20.00'), findsOneWidget);
      await escribirCosto(tester, 'Silla', '124.94');
      expect(
        find.text('Bajó Q0.01: antes Q124.95, ahora Q124.94'),
        findsOneWidget,
      );
      await escribirCosto(tester, 'Silla', '124.95');
      expect(find.text('Costó lo mismo que antes.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // También se ve en la tienda, en la lista.
      await escribirCosto(tester, 'Silla', '131');
      await tocar(tester, 'Comprar');
      expect(
        find.text('Subió Q6.05: antes Q124.95, ahora Q131.00'),
        findsOneWidget,
      );
    });
  }

  testWidgets('tocar otra cosa o salir de la app también guarda el precio', (
    tester,
  ) async {
    await abrir(tester);
    await revisar(tester);
    await tester.enterText(costo('Silla'), '131');
    await tocar(tester, 'Comprar');
    expect(api.delViaje.values.single.marca!.precio, d('131'));

    await tocar(tester, 'Revisar precios');
    await tester.enterText(costo('Silla'), '132');
    for (final estado in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(estado);
    }
    await tester.pump();
    expect(api.delViaje.values.single.marca!.precio, d('132'));
    for (final estado in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(estado);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('un precio que no es válido no se guarda y lo dice', (
    tester,
  ) async {
    comprada(cosaDeEncargo('e1', 'l1'), precio: '131');
    await abrir(tester);
    await revisar(tester);

    await escribirCosto(tester, 'Silla', '12,5');
    expect(find.text('No es válido'), findsOneWidget);
    expect(api.porLaRuta, isEmpty);

    await escribirCosto(tester, 'Silla', '');
    expect(api.delViaje.values.single.marca!.precio, isNull);
    expect(find.text('Falta 1 precio.'), findsOneWidget);
  });

  testWidgets(
    'sin conexión se escribe lo que costó, pero no se cambia el precio al Cliente',
    (tester) async {
      final caja = await abrir(tester);
      await revisar(tester);
      api.conectada = false;
      await escribirCosto(tester, 'Silla', '131');
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
      expect(find.text('Gana Q38.00'), findsOneWidget);
      expect(find.text('Sin subir'), findsOneWidget);

      await tocar(tester, 'Cambiar precio');
      await proponer(tester, '158');
      await tocar(tester, 'Guardar precio');
      expect(
        find.text(
          'Esto necesita internet. Revise la conexión e intente de nuevo.',
        ),
        findsOneWidget,
      );
      await tocar(tester, 'Cerrar');
      expect(
        find.text('Precio propuesto: Q158.00 c/u. Todavía no se guarda.'),
        findsOneWidget,
      );

      api.conectada = true;
      await tester.runAsync(caja.sincronizar);
      await tester.pumpAndSettle();
      expect(api.delViaje.values.single.marca!.precio, d('131'));
      expect(guardada().precio, d('150'));
      await tocar(tester, 'Cambiar precio');
      await tocar(tester, 'Guardar precio');
      expect(guardada().precio, d('158'));
      expect(find.textContaining('Precio propuesto'), findsNothing);
      expect(find.text('Precio al Cliente: Q158.00 c/u'), findsOneWidget);
      expect(
        find.text('Cambió el precio al Cliente: antes Q150.00, ahora Q158.00'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'preguntarle al Cliente no cambia el precio ni pierde lo propuesto',
    (tester) async {
      comprada(cosaDeEncargo('e1', 'l1'), precio: '131');
      final base = BaseLocalSqlite.enMemoria();
      addTearDown(base.cerrar);
      await abrir(tester, base: base);
      await revisar(tester);
      await tocar(tester, 'Cambiar precio');
      expect(find.text('Costó Q131.00 c/u'), findsOneWidget);

      await tocar(tester, 'Usar Q158.00');
      expect(find.text('Con este precio'), findsOneWidget);
      expect(find.text('Gana Q54.00'), findsOneWidget);
      await tocar(tester, 'Preguntarle al Cliente');
      const mensaje =
          'Hola Marta Pérez, le saluda Mi Tienda. El precio de 2 × Silla cambió: '
          'antes Q150.00 c/u, ahora Q158.00 c/u. En total serían Q316.00. '
          '¿Está de acuerdo?';
      expect(find.text(mensaje), findsOneWidget);
      await tocar(tester, 'Abrir WhatsApp');

      expect(abiertos.single.path, '/50255550101');
      expect(abiertos.single.queryParameters, {'text': mensaje});
      expect(find.textContaining('nvió'), findsNothing);
      expect(find.textContaining('nviado'), findsNothing);
      expect(guardada().precio, d('150'));

      // El dispositivo cerró la app mientras estaba en WhatsApp.
      await abrir(tester, base: base);
      await revisar(tester);
      await tocar(tester, 'Cambiar precio');
      expect(find.widgetWithText(TextField, '158.00'), findsOneWidget);
      await tocar(tester, 'Guardar precio');
      expect(guardada().precio, d('158'));
      expect(guardada().cambios.single.usuario, 'Ana');
    },
  );

  testWidgets('si otro cambió el precio antes, lo dice y usa el de ahora', (
    tester,
  ) async {
    comprada(cosaDeEncargo('e1', 'l1'), precio: '131');
    await abrir(tester);
    await revisar(tester);
    await tocar(tester, 'Cambiar precio');
    await proponer(tester, '158');
    await api.cambiarPrecio(dueno, 'e1', 'l1', d('152'), d('150'));

    await tocar(tester, 'Guardar precio');

    expect(guardada().precio, d('152'));
    expect(
      find.textContaining('Alguien cambió este precio antes'),
      findsOneWidget,
    );
    expect(find.text('Precio actual: Q152.00 c/u'), findsOneWidget);
    expect(
      find.text(
        'El precio cambió después de que escribió este: antes Q150.00, ahora Q152.00.',
      ),
      findsOneWidget,
    );
    await tocar(tester, 'Preguntarle al Cliente');
    expect(find.textContaining('antes Q152.00 c/u'), findsOneWidget);
    await tocar(tester, 'Cerrar');
    await tocar(tester, 'Guardar precio');
    expect(guardada().precio, d('158'));
  });

  testWidgets('lo entregado mientras se decidía ya no cambia, y lo dice', (
    tester,
  ) async {
    comprada(cosaDeEncargo('e1', 'l1'), precio: '131');
    await abrir(tester);
    await revisar(tester);
    await tocar(tester, 'Cambiar precio');
    await proponer(tester, '158');
    api.anotados = [encargo(EstadoDeLinea.entregado)];

    await tocar(tester, 'Guardar precio');

    expect(
      find.text('Eso ya se entregó o se canceló: ya no cambia.'),
      findsWidgets,
    );
    expect(guardada().precio, d('150'));
    await tocar(tester, 'Cerrar');
    expect(find.text('Cambiar precio'), findsNothing);
    expect(find.text('Ya se entregó al Cliente'), findsOneWidget);
    expect(find.text('Gana Q38.00'), findsOneWidget);
    expect(find.textContaining('Sugerido'), findsNothing);
  });

  testWidgets(
    'lo de la tienda dice su precio de venta y no tiene a quién preguntarle',
    (tester) async {
      api.anotados = [encargo(EstadoDeLinea.cancelado)];
      comprada(cosaDeEncargo('e1', 'l1'), precio: '131');
      comprada(cosaDeLaTienda('p1'), precio: '66.95', cantidad: '6');
      await abrir(tester);
      await revisar(tester);

      expect(find.text('6 × Aceite'), findsOneWidget);
      expect(find.text('Para la tienda'), findsNWidgets(2));
      expect(find.text('Encargo cancelado: va a Existencias'), findsOneWidget);
      expect(find.text('Precio de venta: Q81.00 c/u'), findsOneWidget);
      expect(find.text('Gana Q84.30'), findsOneWidget);
      expect(
        find.text('No hay un precio anterior para comparar.'),
        findsOneWidget,
      );
      expect(find.text('Cambiar precio'), findsNothing);
    },
  );

  testWidgets('un precio pagado que no quedó se ve y dice cuál quedó', (
    tester,
  ) async {
    final caja = await abrir(tester);
    await revisar(tester);
    api.conectada = false;
    await escribirCosto(tester, 'Silla', '131');
    await tester.runAsync(pumpEventQueue);
    api.conectada = true;
    final cosa = cosaDeEncargo('e1', 'l1');
    api.delViaje[cosa] = LineaDelViaje(
      cosa,
      marca: Marca(EstadoEnLista.comprado, proveedorId: 'ps', precio: d('129')),
      marcaEn: DateTime.now().toUtc().add(const Duration(minutes: 1)),
    );
    await tester.runAsync(caja.sincronizar);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, '129.00'), findsOneWidget);
    await tocar(tester, 'Ver');
    expect(find.text('Comprado: 2 × Silla · Q131.00 c/u'), findsOneWidget);
    expect(
      find.textContaining('Alguien escribió otro precio después'),
      findsOneWidget,
    );
    expect(find.text('Quedó en Q129.00 c/u'), findsOneWidget);
    await tocar(tester, 'Usar mi precio');
    expect(api.delViaje[cosa]!.marca!.precio, d('131'));
    expect(find.widgetWithText(TextField, '131.00'), findsOneWidget);
  });

  testWidgets('sin nada comprado lo dice, y el Cajero no lo tiene', (
    tester,
  ) async {
    api
      ..delViaje.clear()
      ..anotados = [encargo(EstadoDeLinea.pendiente)];
    await abrir(tester);
    await revisar(tester);
    expect(find.text('Marque primero lo que ya compró.'), findsOneWidget);

    await abrir(tester, usuario: cajero);
    expect(find.text('Compras'), findsNothing);
  });
}
