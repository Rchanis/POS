import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/pantallas/foto.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

/// Una imagen de un punto.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late ApiFalsa api;

  setUp(() => api = ApiFalsa()..encendidas = {Funcion.encargos});

  Future<Caja> abrir(
    WidgetTester tester,
    Usuario usuario, {
    Size tamano = celular,
    String pantalla = 'Encargos',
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
    await tester.tap(find.text(pantalla));
    await tester.pumpAndSettle();
    return caja;
  }

  Finder campo(String nombre) => find.widgetWithText(TextField, nombre);

  Future<void> escribir(
    WidgetTester tester,
    String nombre,
    String texto,
  ) async {
    await tester.ensureVisible(campo(nombre));
    await tester.enterText(campo(nombre), texto);
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  bool sePuede(WidgetTester tester, String boton) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, boton))
      .enabled;

  Encargo encargo(
    String id,
    List<EstadoDeLinea> estados, {
    String cosa = 'Silla',
    String? costo,
  }) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      for (final (i, estado) in estados.indexed)
        LineaDeEncargo(
          id: '$id-$i',
          descripcion: '$cosa $i',
          cantidad: Decimal.one,
          precio: Decimal.parse('342'),
          costoEstimado: costo == null ? null : Decimal.parse(costo),
          estado: estado,
        ),
    ],
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets('en $nombre, el Dueño anota dos cosas con precio sugerido', (
      tester,
    ) async {
      await abrir(tester, dueno, tamano: tamano);
      await tocar(tester, 'Nuevo Encargo');
      expect(sePuede(tester, 'Guardar Encargo'), isFalse);

      await escribir(tester, 'Cliente', 'perez');
      await tocar(tester, 'Marta Pérez');
      expect(find.text('Registrado · 5555-0101'), findsOneWidget);

      await escribir(tester, '¿Qué quiere?', 'Licuadora');
      expect(sePuede(tester, 'Guardar Encargo'), isFalse); // falta el precio
      await escribir(tester, 'Costo estimado c/u', '285');
      expect(find.text('Sugerido: Q342.00 (costo + 20%)'), findsOneWidget);
      await escribir(tester, 'Cantidad', '2');
      await tocar(tester, 'Agregar otra cosa al Encargo');

      await escribir(tester, '¿Qué más quiere?', 'arroz');
      await tocar(tester, 'Arroz 10 lb');
      await escribir(tester, 'Precio al Cliente c/u', '60');
      await tocar(tester, 'Guardar Encargo');

      final lineas = api.anotados.single.lineas;
      expect(
        lineas.map((l) => (l.descripcion, '${l.cantidad}', '${l.precio}')),
        [('Licuadora', '2', '342'), ('Arroz 10 lb', '1', '60')],
      );
      expect(lineas.map((l) => l.productoId), [null, 'p1']);
      expect('${lineas.first.costoEstimado}', '285');
      // Queda abierto el detalle.
      expect(find.text('Total por entregar'), findsOneWidget);
      expect(find.text('Q744.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('el Cajero anota, pero no ve costos ni el precio sugerido', (
    tester,
  ) async {
    api.anotados = [
      encargo('e1', [EstadoDeLinea.pendiente], costo: '285'),
    ];
    await abrir(tester, cajero, tamano: computadora);
    await tocar(tester, 'Marta Pérez');
    expect(find.text('Silla 0'), findsOneWidget);
    expect(find.textContaining('osto'), findsNothing);
    expect(find.text('Cambiar precio'), findsNothing);

    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, '¿Qué quiere?', 'Silla');
    expect(find.textContaining('osto'), findsNothing);
    expect(find.textContaining('Sugerido'), findsNothing);
  });

  testWidgets('una cosa descrita lleva enlace y foto', (tester) async {
    final antes = pedirFoto;
    pedirFoto = (_) async => png;
    addTearDown(() => pedirFoto = antes);
    await abrir(tester, cajero);
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, 'Cliente', 'Marta');
    await tocar(tester, 'Marta Pérez');
    await escribir(tester, '¿Qué quiere?', 'Silla');
    await escribir(tester, 'Precio al Cliente c/u', '100');

    await escribir(tester, 'Enlace (opcional)', 'javascript:alert(1)');
    expect(
      find.text('El enlace debe empezar con http:// o https://.'),
      findsOneWidget,
    );
    expect(sePuede(tester, 'Guardar Encargo'), isFalse);

    await escribir(tester, 'Enlace (opcional)', 'https://ejemplo.com/silla');
    await tocar(tester, 'Elegir foto');
    await tocar(tester, 'Guardar Encargo');

    final linea = api.anotados.single.lineas.single;
    expect(linea.enlace, 'https://ejemplo.com/silla');
    expect(api.fotos[linea.fotoId], png);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('un archivo que no es foto se rechaza al elegirlo', (
    tester,
  ) async {
    final antes = pedirFoto;
    pedirFoto = (_) async => Uint8List.fromList('hola'.codeUnits);
    addTearDown(() => pedirFoto = antes);
    await abrir(tester, cajero);
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, '¿Qué quiere?', 'Silla');

    await tocar(tester, 'Elegir foto');

    expect(find.textContaining('Esa foto no sirve'), findsOneWidget);
  });

  testWidgets('un Cliente con teléfono repetido pregunta si es el mismo', (
    tester,
  ) async {
    await abrir(tester, cajero);
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, 'Cliente', 'Doña Marta');
    await escribir(tester, 'Teléfono', '5555-0101');
    await escribir(tester, '¿Qué quiere?', 'Silla');
    await escribir(tester, 'Precio al Cliente c/u', '100');

    await tocar(tester, 'Guardar Encargo');
    expect(
      find.text(
        'Ya existe un Cliente con este teléfono: Marta Pérez. ¿Es el mismo?',
      ),
      findsOneWidget,
    );
    await tocar(tester, 'Sí, es el mismo');

    expect(api.registrados, hasLength(1));
    expect(api.anotados.single.clienteId, 'c1');
  });

  testWidgets(
    'si falla y se cambia el Cliente nuevo, el Encargo es de ese otro',
    (tester) async {
      await abrir(tester, cajero);
      await tocar(tester, 'Nuevo Encargo');
      await escribir(tester, 'Cliente', 'Rosa');
      await escribir(tester, 'Teléfono', '4444-0001');
      await escribir(tester, '¿Qué quiere?', 'Silla');
      await escribir(tester, 'Precio al Cliente c/u', '100');
      api.encendidas = {};
      await tocar(tester, 'Guardar Encargo');
      expect(api.anotados, isEmpty);

      api.encendidas = {Funcion.encargos};
      await escribir(tester, 'Cliente', 'Julia');
      await escribir(tester, 'Teléfono', '4444-0002');
      await tocar(tester, 'Guardar Encargo');

      final julia = api.registrados.singleWhere((c) => c.nombre == 'Julia');
      expect(api.anotados.single.clienteId, julia.id);
    },
  );

  testWidgets('en celular, con todo encendido, el menú se lee completo', (
    tester,
  ) async {
    api.encendidas = {...Funcion.values};
    await abrir(tester, dueno);

    for (final nombre in [
      'Inicio', 'Buscar', 'Encargos', 'Entradas', 'Compras', //
    ]) {
      final texto = find.text(nombre).last;
      final boton = find.ancestor(of: texto, matching: find.byType(TextButton));
      final (t, b) = (tester.getRect(texto), tester.getRect(boton));
      expect(b.contains(t.topLeft) && b.contains(t.bottomRight), isTrue);
    }
  });

  testWidgets('mientras guarda no se puede cerrar la hoja', (tester) async {
    await abrir(tester, cajero);
    await tocar(tester, 'Nuevo Encargo');
    await escribir(tester, 'Cliente', 'Marta');
    await tocar(tester, 'Marta Pérez');
    await escribir(tester, '¿Qué quiere?', 'Silla');
    await escribir(tester, 'Precio al Cliente c/u', '100');
    final lenta = Completer<void>();
    api.demoraDeAnotar = lenta.future;
    await tocar(tester, 'Guardar Encargo');

    await tocar(tester, 'Cerrar');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Guardar Encargo'), findsOneWidget);

    lenta.complete();
    await tester.pumpAndSettle();
    expect(find.text('Guardar Encargo'), findsNothing);
    expect(api.anotados, hasLength(1));
  });

  testWidgets(
    'sin conexión se anota para un Cliente registrado, no para uno nuevo',
    (tester) async {
      final caja = await abrir(tester, cajero);
      api.conectada = false;
      await tocar(tester, 'Nuevo Encargo');
      await escribir(tester, 'Cliente', 'Nueva');
      await escribir(tester, 'Teléfono', '4444-0000');
      await escribir(tester, '¿Qué quiere?', 'Silla');
      await escribir(tester, 'Precio al Cliente c/u', '100');
      await tocar(tester, 'Guardar Encargo');
      expect(
        find.textContaining('Registrar un Cliente nuevo necesita internet'),
        findsOneWidget,
      );

      await escribir(tester, 'Cliente', 'Marta');
      await tocar(tester, 'Marta Pérez');
      await tocar(tester, 'Guardar Encargo');
      expect(find.text('Sin subir'), findsOneWidget);
      expect(find.textContaining('se sube solo'), findsOneWidget);

      api.conectada = true;
      await caja.sincronizar();
      await tester.pumpAndSettle();
      expect(find.text('Sin subir'), findsNothing);
      expect(api.anotados.single.lineas.single.descripcion, 'Silla');
    },
  );

  testWidgets('lo rechazado se ve con su motivo aunque apaguen Encargos', (
    tester,
  ) async {
    final caja = await abrir(tester, cajero);
    api.conectada = false;
    await caja.encargos.anotar(encargo('e9', [EstadoDeLinea.pendiente]), {});
    await tester.pumpAndSettle();
    api
      ..conectada = true
      ..encendidas = {}
      ..rechazosDeCola = {'e9': 'cliente_desconocido'};
    await caja.sincronizar();
    await tester.pumpAndSettle();

    expect(find.text('Encargos'), findsNothing);
    expect(find.text('1 Encargo no se pudo subir.'), findsOneWidget);
    await tocar(tester, 'Ver');
    expect(
      find.text('Ese Cliente no está registrado en el Negocio.'),
      findsOneWidget,
    );

    await tocar(tester, 'Descartar');
    expect(find.text('¿Descartar este Encargo?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(caja.encargos.lista, isEmpty);
  });

  testWidgets('lo que hizo fallar al servidor se ve y se puede reintentar', (
    tester,
  ) async {
    final caja = await abrir(tester, cajero);
    api.fallas = {'e9'};
    await caja.encargos.anotar(encargo('e9', [EstadoDeLinea.pendiente]), {});
    await tester.pumpAndSettle();

    await tocar(tester, 'Ver');
    expect(find.textContaining('El servidor falló con esto'), findsOneWidget);
    api.fallas = {};
    await tocar(tester, 'Reintentar');

    expect(api.anotados.single.id, 'e9');
    expect(find.textContaining('no se pudo subir'), findsNothing);
  });

  testWidgets('el Dueño cambia el precio y queda en el historial', (
    tester,
  ) async {
    api.anotados = [
      encargo('e1', [EstadoDeLinea.pendiente, EstadoDeLinea.entregado]),
    ];
    await abrir(tester, dueno);
    await tocar(tester, 'Marta Pérez');
    expect(find.text('Cambiar precio'), findsOneWidget); // no en lo entregado

    await tocar(tester, 'Cambiar precio');
    await tester.enterText(find.byType(TextField).last, '350.50');
    await tester.pumpAndSettle();
    await tocar(tester, 'Guardar precio');

    expect(
      find.textContaining('Antes Q342.00, después Q350.50 · Ana, 09/01/2027'),
      findsOneWidget,
    );
    expect(find.text('Q350.50'), findsWidgets);
  });

  testWidgets('la lista se filtra por estado y por lo escrito', (tester) async {
    api.anotados = [
      encargo('e1', [EstadoDeLinea.pendiente]),
      encargo('e2', [
        EstadoDeLinea.tienda,
        EstadoDeLinea.pendiente,
      ], cosa: 'Mesa'),
      encargo('e3', [EstadoDeLinea.entregado], cosa: 'Olla'),
    ];
    await abrir(tester, dueno);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('Llegó una parte'), findsOneWidget);
    expect(find.text('Olla 0'), findsNothing);

    await tocar(tester, 'Para entregar');
    expect(find.text('Silla 0'), findsNothing);
    expect(find.text('Mesa 0, Mesa 1'), findsOneWidget);

    await tocar(tester, 'Cerrados');
    expect(find.text('Olla 0'), findsOneWidget);

    await tocar(tester, 'Abiertos');
    await tester.enterText(find.byType(TextField), 'SILLA');
    await tester.pumpAndSettle();
    expect(find.text('Silla 0'), findsOneWidget);
    expect(find.text('Mesa 0, Mesa 1'), findsNothing);
  });

  testWidgets('del buscador sin resultados se abre un Encargo con lo escrito', (
    tester,
  ) async {
    await abrir(tester, cajero, pantalla: 'Buscar');
    await tester.enterText(find.byType(TextField), 'arróz');
    await tester.pumpAndSettle();
    expect(find.text('Arroz 10 lb'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Silla blanca');
    await tester.pumpAndSettle();
    expect(find.text('No está en la tienda.'), findsOneWidget);
    await tocar(tester, 'Anotar como Encargo');

    expect(
      tester.widget<TextField>(campo('¿Qué quiere?')).controller!.text,
      'Silla blanca',
    );
    await escribir(tester, 'Cliente', 'Marta');
    await tocar(tester, 'Marta Pérez');
    await escribir(tester, 'Precio al Cliente c/u', '100');
    await tocar(tester, 'Guardar Encargo');

    expect(find.text('Total por entregar'), findsOneWidget);
    expect(find.text('1 × Silla blanca'), findsOneWidget);
  });

  testWidgets('con Encargos apagada el buscador no los ofrece', (tester) async {
    api.encendidas = {};
    await abrir(tester, cajero, pantalla: 'Buscar');
    await tester.enterText(find.byType(TextField), 'Silla');
    await tester.pumpAndSettle();

    expect(find.text('No está en la tienda.'), findsOneWidget);
    expect(find.text('Anotar como Encargo'), findsNothing);
  });

  testWidgets('el Dueño cambia el porcentaje en Configuración', (tester) async {
    final caja = await abrir(tester, dueno, pantalla: 'Configuración');
    final porcentaje = find.byKey(const ValueKey('porcentaje'));
    expect(tester.widget<TextField>(porcentaje).controller!.text, '20');

    await tester.enterText(porcentaje, '35');
    await tester.pumpAndSettle();
    await tocar(tester, 'Guardar');

    expect('${api.porcentaje}', '35');
    expect('${caja.encargos.porcentaje}', '35');
  });

  testWidgets('la hoja se cierra si cambia el Usuario', (tester) async {
    final caja = await abrir(tester, dueno);
    await tocar(tester, 'Nuevo Encargo');

    caja.salir();
    await tester.pumpAndSettle();

    expect(find.text('Guardar Encargo'), findsNothing);
    expect(find.text('¿Quién va a usar la Caja?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
