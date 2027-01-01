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
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/precio_confirmado.dart';
import 'package:pos/formato.dart';
import 'package:pos/pantallas/codigo_del_proveedor.dart';
import 'package:pos/pantallas/mensaje.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

/// Buscar un código en la página del Proveedor y confirmar el precio.
void main() {
  late ApiFalsa api;
  late List<Uri> abiertos;
  late List<String> copiados;
  late bool hayNavegador;

  const suya = 'https://ejemplo.com/p/{codigo}';
  final silla = cosaDeEncargo('e1', 'l1');

  setUp(() {
    abiertos = [];
    copiados = [];
    hayNavegador = true;
    final antes = lanzarEnlace;
    lanzarEnlace = (enlace) async {
      abiertos.add(enlace);
      return hayNavegador;
    };
    addTearDown(() => lanzarEnlace = antes);
    api = ApiFalsa()
      ..encendidas = {...Funcion.values}
      ..catalogo = [
        Producto(id: 'p1', nombre: 'Aceite', precio: Decimal.fromInt(81)),
      ]
      ..susProveedores = [
        const Proveedor(id: 'my', nombre: 'Mayoreo'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio', busqueda: suya),
      ]
      ..deProductos = [
        ProveedorDeProducto(
          productoId: 'p1',
          proveedorId: 'my',
          habitual: true,
          ultimoPrecio: Decimal.fromInt(60),
          ultimoPrecioFecha: DateTime(2026, 12, 20),
        ),
      ]
      ..minimos = {'p1': Decimal.fromInt(4)}
      ..codigos = {
        'p1': const [CodigoEnProveedor('my', 'AC-9')],
      }
      ..anotados = [
        Encargo(
          id: 'e1',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            LineaDeEncargo(
              id: 'l1',
              descripcion: 'Silla',
              cantidad: Decimal.one,
              precio: Decimal.fromInt(342),
              codigos: const [CodigoEnProveedor('ps', '00/7')],
            ),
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

  const buscar = 'Buscar en PriceSmart socio';
  const campo = 'Precio que vio hoy, sin comprar todavía';

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre busca, confirma y compara lo pagado', (
      tester,
    ) async {
      final caja = await abrir(tester, tamano: tamano, pantalla: 'Compras');

      // Solo el Proveedor con dirección.
      expect(find.text(buscar), findsOneWidget);
      expect(find.textContaining('Buscar en'), findsOneWidget);
      await tocar(tester, buscar);
      expect(abiertos, [Uri.parse('https://ejemplo.com/p/00%2F7')]);

      await tester.tap(find.textContaining('Silla').first);
      await tester.pumpAndSettle();
      await tocar(tester, 'Confirmar precio');
      expect(find.text('Confirmar precio en PriceSmart socio'), findsOneWidget);
      await escribir(tester, campo, '300.50');
      await tocar(tester, 'Confirmar precio');
      expect(find.text('Confirmado hoy: Q300.50'), findsWidgets);
      expect(api.confirmados.single.cosa, silla);

      await escribir(tester, 'Precio c/u (opcional)', '310');
      await tocar(tester, 'Comprado');
      expect(find.text('Confirmado hoy: Q300.50'), findsNothing);
      expect(
        find.textContaining('Subió Q9.50'),
        findsWidgets,
        reason: 'contra lo confirmado',
      );
      expect(caja.compras.cosas.first.confirmado!.precio, d('300.50'));

      await tocar(tester, 'Revisar precios');
      expect(
        find.text(
          'Comparado con el precio confirmado en PriceSmart socio '
          'el ${fecha(DateTime.now())}.',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('dice la fecha de lo confirmado otro día, también sin precio', (
    tester,
  ) async {
    api.confirmados = [
      PrecioConfirmado(
        cosa: silla,
        proveedorId: 'ps',
        precio: d('300'),
        en: DateTime(2026, 12, 29, 10).toUtc(),
      ),
    ];
    final caja = await abrir(tester, pantalla: 'Compras');
    expect(find.text('Confirmado el 29/12/2026: Q300.00'), findsOneWidget);

    final cosa = caja.compras.cosas.first;
    await caja.compras.comprar(
      cosa,
      cantidad: cosa.cantidad,
      proveedorId: 'ps',
    );
    await tester.pumpAndSettle();
    await tocar(tester, 'Revisar precios (1)');
    expect(
      find.textContaining('Confirmado el 29/12/2026: Q300.00.'),
      findsOneWidget,
    );
    expect(find.textContaining('Antes costó'), findsNothing);
  });

  testWidgets('si no se abre el navegador lo dice y el código se copia', (
    tester,
  ) async {
    hayNavegador = false;
    await abrir(tester, pantalla: 'Compras');

    await tocar(tester, buscar);
    expect(
      find.text(
        'No se pudo abrir el navegador. Copie el código y búsquelo usted.',
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is CodigoDelProveedor && w.codigo == '00/7',
      ),
    );
    await tester.pump();
    expect(copiados, ['00/7']);
    await tester.pumpAndSettle(const Duration(seconds: 4));
  });

  testWidgets('sin conexión no confirma, lo dice y no pierde lo escrito', (
    tester,
  ) async {
    await abrir(tester, pantalla: 'Compras');
    await tester.tap(find.textContaining('Silla').first);
    await tester.pumpAndSettle();
    await tocar(tester, 'Confirmar precio');
    FilledButton boton() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Confirmar precio'),
    );
    expect(boton().onPressed, isNull);
    await escribir(tester, campo, '12,5');
    expect(boton().onPressed, isNull);

    await escribir(tester, campo, '300');
    api.conectada = false;
    await tocar(tester, 'Confirmar precio');
    expect(find.textContaining('Esto necesita internet'), findsOneWidget);
    expect(api.confirmados, isEmpty);

    api.conectada = true;
    await tocar(tester, 'Confirmar precio');
    expect(api.confirmados.single.precio, d('300'));
  });

  testWidgets('en el Encargo también se busca', (tester) async {
    await abrir(tester, pantalla: 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, buscar);
    expect(abiertos, hasLength(1));
  });

  testWidgets('lo confirmado sirve de costo estimado al cambiar el precio', (
    tester,
  ) async {
    final caja = await abrir(tester, pantalla: 'Encargos');
    await caja.confirmados.confirmar(silla, 'ps', d('300'));
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Cambiar precio');
    expect(find.text('Confirmado hoy: Q300.00'), findsWidgets);
    expect(find.textContaining('Gana Q42.00'), findsOneWidget);
  });

  testWidgets('al cotizar se busca antes de poner el precio', (tester) async {
    await abrir(tester, pantalla: 'Encargos');
    await tocar(tester, 'Nuevo Encargo');
    await tester.enterText(
      find.widgetWithText(TextField, '¿Qué quiere?'),
      'Mesa',
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Código del proveedor (opcional)'),
      '77',
    );
    await tester.pumpAndSettle();
    expect(find.text(buscar), findsNothing);
    await tocar(tester, 'PriceSmart socio');
    await tocar(tester, buscar);
    expect('${abiertos.single}', 'https://ejemplo.com/p/77');
  });

  testWidgets('propone la dirección de PriceSmart sin guardarla sola', (
    tester,
  ) async {
    const deGuatemala = 'https://www.pricesmart.com/es-gt/producto/x/{codigo}';
    const direccion = 'Dirección para buscar un código (opcional)';
    String? guardada() =>
        api.susProveedores.firstWhere((p) => p.id == 'pb').busqueda;
    api.susProveedores = [
      ...api.susProveedores,
      const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
    ];
    await abrir(tester, pantalla: 'Compras');
    await tocar(tester, 'Proveedores');
    await tocar(tester, 'Mayoreo');
    expect(find.widgetWithText(TextField, direccion), findsOneWidget);
    expect(find.text('Usar esta dirección'), findsNothing);
    await tocar(tester, 'Volver');

    await tocar(tester, 'PriceSmart empresas');
    expect(find.textContaining(deGuatemala), findsOneWidget);
    await tocar(tester, 'Guardar');
    expect(guardada(), isNull, reason: 'nadie la aceptó');

    await tocar(tester, 'PriceSmart empresas');
    await tocar(tester, 'Usar esta dirección');
    await tocar(tester, 'Guardar');
    expect(guardada(), deGuatemala);

    await tocar(tester, 'PriceSmart empresas');
    await escribir(tester, direccion, 'http://ejemplo.com/{codigo}');
    expect(find.textContaining('Debe empezar con https://'), findsOneWidget);
    await tocar(tester, 'Guardar');
    expect(guardada(), deGuatemala, reason: 'no se puede guardar así');
    await escribir(tester, direccion, '');
    await tocar(tester, 'Guardar');
    expect(guardada(), isNull);
  });

  testWidgets('con la Función apagada no sale en ninguna parte', (
    tester,
  ) async {
    api.confirmados = [
      PrecioConfirmado(
        cosa: cosaDeLaTienda('p1'),
        proveedorId: 'my',
        precio: d('55'),
        en: DateTime.utc(2026, 12, 29),
      ),
    ];
    api.encendidas = {Funcion.encargos, Funcion.compras};
    await abrir(tester, pantalla: 'Compras');
    for (final texto in ['Buscar en', 'Confirmado', '55']) {
      expect(find.textContaining(texto), findsNothing);
    }
    await tester.tap(find.textContaining('Aceite').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Confirmar'), findsNothing);
    await tocar(tester, 'Cerrar');
    await tocar(tester, 'Proveedores');
    await tocar(tester, 'PriceSmart socio');
    expect(find.textContaining('Dirección'), findsNothing);
    expect(find.textContaining('{codigo}'), findsNothing);
  });

  testWidgets('el Cajero no ve nada', (tester) async {
    await abrir(tester, usuario: cajero, pantalla: 'Encargos');
    await tocar(tester, 'Marta Pérez');
    for (final texto in ['Buscar en', 'Confirm', 'Código']) {
      expect(find.textContaining(texto), findsNothing);
    }
  });
}

Decimal d(String monto) => Decimal.parse(monto);
