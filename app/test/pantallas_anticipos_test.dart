import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/documentos.dart';
import 'package:pos/textos/textos_es.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  Encargo encargo({String id = 'e1', String precio = '100.01'}) => Encargo(
    id: id,
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: [
      LineaDeEncargo(
        id: 'l-$id',
        descripcion: 'Silla',
        cantidad: Decimal.one,
        precio: d(precio),
      ),
    ],
  );

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos}
      ..anotados = [encargo()];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  Future<void> abrir(
    WidgetTester tester,
    Usuario usuario, {
    Size tamano = celular,
    bool registrada = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    if (registrada) {
      await caja.entrar(dueno);
      await caja.turnos.registrar();
      caja.salir();
    }
    await tester.pumpWidget(App(caja: caja));
    await tester.pumpAndSettle();
    await tester.tap(find.text(usuario.nombre));
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto).last);
    await tester.pumpAndSettle();
  }

  Future<void> escribir(
    WidgetTester tester,
    String nombre,
    String texto,
  ) async {
    await tester.enterText(find.widgetWithText(TextField, nombre), texto);
    await tester.pumpAndSettle();
  }

  bool sePuede(WidgetTester tester, String boton) => tester
      .widget<FilledButton>(find.widgetWithText(FilledButton, boton).last)
      .enabled;

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets(
      'en $nombre, el Cajero sin Turno pone el Fondo y recibe el 50 %',
      (tester) async {
        await abrir(tester, cajero, tamano: tamano);
        expect(find.text('No hay Turno abierto.'), findsOneWidget);
        await tocar(tester, 'Encargos');
        expect(find.text('Falta Q100.01'), findsOneWidget);
        await tocar(tester, 'Marta Pérez');

        await tocar(tester, 'Recibir Anticipo');
        expect(sePuede(tester, 'Abrir Turno'), isFalse);
        await escribir(tester, 'Fondo inicial', '0');
        await tocar(tester, 'Abrir Turno');

        expect(sePuede(tester, 'Guardar Anticipo'), isFalse);
        await escribir(tester, 'Monto', '100.02');
        expect(find.text('Es más de lo que falta.'), findsOneWidget);
        expect(sePuede(tester, 'Guardar Anticipo'), isFalse);
        await tocar(tester, '50 %');
        await tocar(tester, 'Guardar Anticipo');

        // Su documento, en la serie de la Caja.
        expect(find.text('Anticipo C1-0001'), findsWidgets);
        expect(find.text('Este documento no es una factura'), findsOneWidget);
        expect(find.text('Total del Encargo'), findsOneWidget);
        expect(find.text('Este Anticipo'), findsOneWidget);
        await tocar(tester, 'Cerrar');
        expect(find.text('Q50.00'), findsOneWidget); // lo que falta
        expect(api.anotados.single.anticipos.single.monto, d('50.01'));

        await tocar(tester, 'Recibir Anticipo');
        await tocar(tester, 'Todo');
        await tocar(tester, 'Tarjeta');
        await tocar(tester, 'Guardar Anticipo');
        expect(find.text('Anticipos anteriores'), findsOneWidget);
        await tocar(tester, 'Cerrar');
        expect(find.text('Recibir Anticipo'), findsNothing);
        expect(find.textContaining('· Tarjeta'), findsOneWidget);
      },
    );
  }

  testWidgets('el Corte es a ciegas y después muestra el cuadre', (
    tester,
  ) async {
    await abrir(tester, cajero);
    await tocar(tester, 'Abrir Turno');
    await escribir(tester, 'Fondo inicial', '200');
    await tocar(tester, 'Abrir Turno');
    expect(find.textContaining('· Luis'), findsOneWidget);
    await caja.turnos.recibir(
      'e1',
      monto: d('50'),
      metodo: MetodoDePago.efectivo,
    );
    await caja.turnos.recibir(
      'e1',
      monto: d('30'),
      metodo: MetodoDePago.transferencia,
    );
    await tester.pumpAndSettle();

    await tocar(tester, 'Corte de caja');
    for (final cifra in ['250', '50.00', '30.00', '200.00']) {
      expect(find.textContaining(cifra), findsNothing);
    }
    expect(find.text('Esperado'), findsNothing);
    await escribir(tester, 'Efectivo contado', '237.50');
    await tocar(tester, 'Guardar Corte');

    void seVe() {
      for (final texto in [
        'Faltante Q12.50',
        'Fondo inicial',
        'Q200.00',
        'Anticipos',
        'Q50.00',
        'Esperado',
        'Q250.00',
        'Q237.50',
        'Transferencia (1)',
        'Q30.00',
      ]) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      expect(find.textContaining('Tarjeta'), findsNothing);
    }

    seVe();
    await tocar(tester, 'Cerrar');
    expect(find.text('No hay Turno abierto.'), findsOneWidget);
    await tocar(tester, 'Ver último Corte');
    seVe();
  });

  testWidgets('solo el Dueño ve el total por entregar y lo de más', (
    tester,
  ) async {
    Anticipo anticipo(String id, String monto) => Anticipo(
      id: id,
      numero: 'C2-000$id',
      monto: d(monto),
      metodo: MetodoDePago.efectivo,
      usuario: 'Luis',
      recibidoEn: DateTime.utc(2027, 1, 9, 16),
      total: d('100.01'),
      dejado: d(monto),
    );
    api.anotados = [
      encargo().conAnticipos([anticipo('1', '80'), anticipo('2', '60')]),
      encargo(id: 'e2', precio: '2000').conAnticipos([anticipo('3', '1470')]),
    ];
    await abrir(tester, dueno, registrada: false);

    expect(find.text('Anticipos por entregar'), findsOneWidget);
    expect(find.text('Q1,610.00'), findsOneWidget);
    expect(find.text('Q39.99'), findsOneWidget);
    await tocar(tester, 'Encargos');
    expect(find.text('Sobran Q39.99'), findsOneWidget);
    expect(find.text('Falta Q530.00'), findsOneWidget);

    await tocar(tester, 'Ana');
    await tocar(tester, 'Luis');
    await tocar(tester, 'Inicio');
    expect(find.text('Anticipos por entregar'), findsNothing);
  });

  testWidgets('el Dueño registra la Caja y pide Comprobante', (tester) async {
    await abrir(tester, dueno, registrada: false);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Recibir Anticipo');
    expect(find.textContaining('no es una Caja'), findsOneWidget);
    expect(find.text('Monto'), findsNothing);
    await tester.pump(const Duration(seconds: 10)); // se va el aviso
    await tester.pumpAndSettle();

    await tocar(tester, 'Configuración');
    await tocar(tester, 'Registrar como Caja');
    expect(find.text('Es la Caja 1, con serie C1.'), findsOneWidget);
    final interruptor = find.byKey(const ValueKey('comprobante-transferencia'));
    await tester.ensureVisible(interruptor);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: interruptor, matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(api.conComprobante, {MetodoDePago.transferencia});
    await caja.turnos.abrir(Decimal.zero);

    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Recibir Anticipo');
    await tocar(tester, 'Todo');
    expect(find.text('Comprobante de pago'), findsNothing);
    await tocar(tester, 'Transferencia');
    expect(sePuede(tester, 'Guardar Anticipo'), isFalse);
    await escribir(tester, 'Número de referencia', 'A-77');
    await tocar(tester, 'Guardar Anticipo');
    expect(find.text('A-77'), findsOneWidget);
    expect(api.anotados.single.anticipos.single.referencia, 'A-77');
  });

  testWidgets('si el servidor dice que es de más, lo dice y muestra lo nuevo', (
    tester,
  ) async {
    await abrir(tester, cajero);
    await caja.turnos.abrir(Decimal.zero);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Recibir Anticipo');
    await tocar(tester, 'Todo');
    api.anotados = [encargo(precio: '40')];

    await tocar(tester, 'Guardar Anticipo');

    expect(find.text('Es más de lo que falta.'), findsWidgets);
    expect(find.text('Q40.00'), findsWidgets);
    expect(api.anotados.single.anticipos, isEmpty);
    await tocar(tester, 'Todo');
    await tocar(tester, 'Guardar Anticipo');
    expect(find.text('Anticipo C1-0001'), findsWidgets);
  });

  testWidgets('un Anticipo que falló se ve y no se puede descartar', (
    tester,
  ) async {
    await abrir(tester, cajero);
    await caja.turnos.abrir(Decimal.zero);
    await tester.pumpAndSettle();
    api.conectada = false;
    final anticipo = await caja.turnos.recibir(
      'e1',
      monto: d('50'),
      metodo: MetodoDePago.efectivo,
    );
    await tester.pumpAndSettle(); // termina el intento sin conexión
    api
      ..conectada = true
      ..fallas = {anticipo.id};
    await caja.sincronizar();
    await tester.pumpAndSettle();

    expect(
      find.text('1 movimiento de la Caja no se pudo subir.'),
      findsOneWidget,
    );
    await tocar(tester, 'Ver');
    expect(
      find.text('Anticipo C1-0001 · Q50.00 · Marta Pérez'),
      findsOneWidget,
    );
    expect(find.textContaining('se contarían dos veces'), findsOneWidget);
    expect(find.text('Descartar'), findsNothing);
    api.fallas = {};
    await tocar(tester, 'Reintentar');
    await tocar(tester, 'Cerrar');
    expect(find.textContaining('no se pudo subir'), findsNothing);
  });

  testWidgets('un Encargo que no subió y ya tiene Anticipo no se descarta', (
    tester,
  ) async {
    await abrir(tester, dueno);
    await caja.turnos.abrir(Decimal.zero);
    await tester.pumpAndSettle();
    api.conectada = false;
    await caja.encargos.anotar(encargo(id: 'e2'), {});
    await caja.turnos.recibir(
      'e2',
      monto: d('50'),
      metodo: MetodoDePago.efectivo,
    );
    await tester.pumpAndSettle();
    api
      ..conectada = true
      ..rechazosDeCola['e2'] = 'producto_desconocido';
    await caja.sincronizar();
    await tester.pumpAndSettle();

    await tocar(tester, 'Ver');

    expect(find.textContaining('no se puede descartar'), findsOneWidget);
    expect(find.text('Descartar'), findsNothing);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('con Encargos apagada solo se ve el Turno que quedó abierto', (
    tester,
  ) async {
    await abrir(tester, dueno);
    expect(find.text('Abrir Turno'), findsOneWidget);
    await caja.turnos.abrir(Decimal.zero);
    api.encendidas = {};
    await caja.sincronizar();
    await tester.pumpAndSettle();
    expect(find.text('Corte de caja'), findsOneWidget);
    expect(find.text('Anticipos por entregar'), findsNothing);

    await caja.turnos.cortar(Decimal.zero);
    await tester.pumpAndSettle();
    expect(find.text('Caja 1'), findsNothing);
  });

  test('el documento dice lo del momento aunque después cambie el precio', () {
    final documento = documentoDeAnticipo(
      TextosEs(),
      negocio: 'Mi Tienda',
      cliente: 'Marta Pérez',
      encargo: encargo(precio: '9999'),
      anticipo: Anticipo(
        id: 'a',
        numero: 'C1-0042',
        monto: d('1470'),
        metodo: MetodoDePago.transferencia,
        referencia: 'A-77',
        usuario: 'Luis',
        recibidoEn: DateTime(2027, 1, 9, 9, 5),
        total: d('3240'),
        dejado: d('1570.50'),
      ),
    );

    expect(
      (documento.negocio, documento.titulo),
      ('Mi Tienda', 'Anticipo C1-0042'),
    );
    expect(documento.cosas, ['1 × Silla']);
    expect(documento.datos, [
      ('Fecha', '09/01/2027 09:05'),
      ('Cliente', 'Marta Pérez'),
      ('Recibió', 'Luis'),
      ('Total del Encargo', 'Q3,240.00'),
      ('Anticipos anteriores', 'Q100.50'),
      ('Este Anticipo', 'Q1,470.00'),
      ('Método de pago', 'Transferencia'),
      ('Número de referencia', 'A-77'),
      ('Falta', 'Q1,669.50'),
    ]);
    expect(documento.leyenda, 'Este documento no es una factura');
  });
}
