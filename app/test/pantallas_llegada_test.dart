import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/pantallas/mensaje.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

void main() {
  late ApiFalsa api;
  late List<Uri> abiertos;

  /// Lo que contesta el dispositivo al abrir un enlace.
  late Future<bool> Function() respuesta;

  setUp(() {
    api = ApiFalsa()..encendidas = {Funcion.encargos};
    abiertos = [];
    respuesta = () async => true;
    final antes = lanzarEnlace;
    lanzarEnlace = (enlace) {
      abiertos.add(enlace);
      return respuesta();
    };
    addTearDown(() => lanzarEnlace = antes);
  });

  Future<Caja> abrir(
    WidgetTester tester,
    Usuario usuario, {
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

  LineaDeEncargo linea(
    String id,
    String descripcion,
    String precio,
    EstadoDeLinea estado, {
    String cantidad = '1',
  }) => LineaDeEncargo(
    id: id,
    descripcion: descripcion,
    cantidad: Decimal.parse(cantidad),
    precio: Decimal.parse(precio),
    estado: estado,
  );

  Encargo encargo(String id, List<LineaDeEncargo> lineas) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: lineas,
  );

  for (final (usuario, tamano) in [(dueno, celular), (cajero, computadora)]) {
    testWidgets('${usuario.nombre} marca Llegó cosa por cosa y avisa', (
      tester,
    ) async {
      api.anotados = [
        encargo('e1', [
          linea('a', 'Silla', '342.50', EstadoDeLinea.pendiente, cantidad: '2'),
          linea('b', 'Mesa', '900', EstadoDeLinea.pendiente),
        ]),
      ];
      await abrir(tester, usuario, tamano: tamano);
      await tocar(tester, 'Encargos');
      await tocar(tester, 'Marta Pérez');
      expect(find.text('Avisar que llegó'), findsNothing);

      await tester.tap(find.text('Llegó').first);
      await tester.pumpAndSettle();

      expect(find.text('En la tienda'), findsOneWidget);
      expect(find.text('Llegó una parte'), findsWidgets);
      expect(find.text('Llegó'), findsOneWidget); // la mesa sigue abierta
      await tocar(tester, 'Avisar que llegó');

      expect(find.text('Mensaje para Marta Pérez'), findsOneWidget);
      const mensaje =
          'Hola Marta Pérez, le saluda Mi Tienda. Ya llegó su encargo: 2 × Silla. '
          'Le faltaría pagar Q685.00. ¡Le esperamos!';
      expect(find.text(mensaje), findsOneWidget);
      await tocar(tester, 'Abrir WhatsApp');
      expect(abiertos.single.path, '/50255550101');
      expect(abiertos.single.queryParameters, {'text': mensaje});
      expect(find.textContaining('nvió'), findsNothing);
      expect(find.textContaining('nviado'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (monto, falta, pago) in [
    ('200', 'Q485.00', 'Le faltaría pagar Q485.00.'),
    ('700', 'Q0.00', 'Ya está todo pagado.'),
  ]) {
    testWidgets('con un Anticipo de Q$monto, el mensaje dice: $pago', (
      tester,
    ) async {
      api.anotados = [
        encargo('e1', [
          linea('a', 'Silla', '342.50', EstadoDeLinea.tienda, cantidad: '2'),
          linea('b', 'Mesa', '900', EstadoDeLinea.pendiente),
        ]).conAnticipos([
          Anticipo(
            id: 'a1',
            numero: 'C1-0001',
            monto: Decimal.parse(monto),
            metodo: MetodoDePago.efectivo,
            usuario: 'Luis',
            recibidoEn: DateTime.utc(2027, 1, 9, 16),
            total: Decimal.parse('1585'),
            dejado: Decimal.parse(monto),
          ),
        ]),
      ];
      await abrir(tester, cajero);

      expect(find.textContaining('falta $falta'), findsOneWidget);
      await tocar(tester, 'Avisar');

      expect(
        find.text(
          'Hola Marta Pérez, le saluda Mi Tienda. Ya llegó su encargo: '
          '2 × Silla. $pago ¡Le esperamos!',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('mientras responde, "Llegó" no se puede tocar otra vez', (
    tester,
  ) async {
    api.anotados = [
      encargo('e1', [linea('a', 'Silla', '100', EstadoDeLinea.pendiente)]),
    ];
    await abrir(tester, dueno);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    final lenta = Completer<void>();
    api.demoraDeLlego = lenta.future;

    await tocar(tester, 'Llegó');
    await tocar(tester, 'Llegó');
    lenta.complete();
    await tester.pumpAndSettle();

    expect(api.llegadas, 1);
    expect(find.text('Listo para entregar'), findsOneWidget);
  });

  testWidgets('sin conexión lo dice y deja intentar de nuevo', (tester) async {
    api.anotados = [
      encargo('e1', [linea('a', 'Silla', '100', EstadoDeLinea.pendiente)]),
    ];
    await abrir(tester, cajero);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    api.conectada = false;
    await tocar(tester, 'Llegó');
    expect(find.textContaining('Esto necesita internet'), findsOneWidget);
    expect(find.text('En la tienda'), findsNothing);

    api.conectada = true;
    await tocar(tester, 'Llegó');
    expect(find.text('En la tienda'), findsOneWidget);
  });

  testWidgets('con Compras encendida, lo marca el Viaje y no cada línea', (
    tester,
  ) async {
    api
      ..encendidas = {Funcion.encargos, Funcion.compras}
      ..anotados = [
        encargo('e1', [
          linea('a', 'Silla', '100', EstadoDeLinea.comprado),
          linea('b', 'Mesa', '100', EstadoDeLinea.tienda),
        ]),
      ];
    await abrir(tester, dueno);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');

    expect(find.text('Llegó'), findsNothing);
    expect(find.text('Avisar que llegó'), findsOneWidget);
  });

  testWidgets('el mensaje se puede corregir y copiar; nada se envía solo', (
    tester,
  ) async {
    String? copiado;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (llamada) async {
        if (llamada.method == 'Clipboard.setData') {
          copiado = (llamada.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    api
      ..registrados = [
        const Cliente(id: 'c1', nombre: 'Rosa', telefono: '555-01'),
      ]
      ..anotados = [
        encargo('e1', [linea('a', 'Silla', '100', EstadoDeLinea.tienda)]),
      ];
    await abrir(tester, cajero);
    await tocar(tester, 'Avisar');
    expect(abiertos, isEmpty);
    expect(
      find.textContaining('no sirve para WhatsApp', findRichText: true),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'Hola & adiós');
    respuesta = () async => throw PlatformException(code: 'sin_app');
    await tocar(tester, 'Abrir WhatsApp');
    expect('${abiertos.single}', startsWith('https://wa.me/?text='));
    expect(abiertos.single.queryParameters, {'text': 'Hola & adiós'});
    expect(find.textContaining('No se pudo abrir WhatsApp'), findsOneWidget);

    await tocar(tester, 'Copiar');
    expect(copiado, 'Hola & adiós');
    expect(find.text('Copiado'), findsOneWidget);
  });

  testWidgets('si lo que llegó no cuesta nada más, no pide pagar', (
    tester,
  ) async {
    api.anotados = [
      encargo('e1', [
        linea('a', 'Hilo', '1', EstadoDeLinea.tienda, cantidad: '0.001'),
      ]),
    ];
    await abrir(tester, cajero);
    await tocar(tester, 'Avisar');

    expect(find.textContaining('Ya está todo pagado.'), findsOneWidget);
  });

  testWidgets('el inicio lista lo que ya llegó y abre ese Encargo', (
    tester,
  ) async {
    api.anotados = [
      encargo('e1', [
        linea('a', 'Silla', '100', EstadoDeLinea.tienda),
        linea('b', 'Mesa', '900', EstadoDeLinea.pendiente),
      ]),
      encargo('e2', [linea('a', 'Olla', '50', EstadoDeLinea.pendiente)]),
      encargo('e3', [linea('a', 'Taza', '50', EstadoDeLinea.entregado)]),
    ];
    final caja = await abrir(tester, cajero);
    expect(find.text('Listos para entregar'), findsOneWidget);
    expect(find.text('Silla · falta Q100.00'), findsOneWidget);
    expect(find.textContaining('Mesa'), findsNothing);
    expect(find.textContaining('Olla'), findsNothing);
    expect(find.textContaining('Taza'), findsNothing);

    await tocar(tester, 'Marta Pérez');
    expect(find.text('Total por entregar'), findsOneWidget);
    expect(find.text('1 × Mesa'), findsOneWidget);

    await tocar(tester, 'Inicio');
    api.encendidas = {};
    await caja.sincronizar();
    await tester.pumpAndSettle();
    expect(find.text('Listos para entregar'), findsNothing);
    expect(find.text('Avisar'), findsNothing);
  });

  testWidgets('sin nada por entregar, el inicio lo dice', (tester) async {
    await abrir(tester, dueno);

    expect(find.text('Nada por entregar todavía.'), findsOneWidget);
  });
}
