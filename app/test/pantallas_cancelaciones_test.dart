import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pos/app.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/cancelacion.dart';
import 'package:pos/pantallas/hoja.dart';

import 'api_falsa.dart';

const celular = Size(390, 844);
const computadora = Size(1280, 800);

Decimal d(String monto) => Decimal.parse(monto);

void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa()..encendidas = {Funcion.encargos};
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  /// Con el Turno abierto, un Encargo con esas cosas en la tienda y, si se dice, un Anticipo en efectivo.
  Future<void> abrir(
    WidgetTester tester,
    Usuario usuario, {
    Map<String, String> cosas = const {'Refrigeradora': '3240'},
    String? anticipo,
    String fondo = '0',
    MetodoDePago metodo = MetodoDePago.efectivo,
    Size tamano = celular,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = tamano;
    addTearDown(tester.view.reset);
    api.anotados = [
      Encargo(
        id: 'e1',
        clienteId: 'c1',
        anotadoEn: DateTime.utc(2027, 1, 9, 15),
        lineas: [
          for (final MapEntry(key: nombre, value: precio) in cosas.entries)
            LineaDeEncargo(
              id: nombre,
              descripcion: nombre,
              cantidad: Decimal.one,
              precio: d(precio),
              costoEstimado: d('777.77'),
              estado: EstadoDeLinea.tienda,
            ),
        ],
      ),
    ];
    await caja.entrar(dueno);
    await caja.turnos.registrar();
    await caja.turnos.abrir(d(fondo));
    if (anticipo != null) {
      await caja.turnos.recibir('e1', monto: d(anticipo), metodo: metodo);
    }
    caja.salir();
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

  Future<void> irACancelar(WidgetTester tester) async {
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Cancelar Encargo');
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

  Finder dato(String nombre, String valor) => find.byWidgetPredicate(
    (w) => w is Dato && w.nombre == nombre && w.valor == valor,
  );

  for (final (nombre, tamano) in [
    ('celular', celular),
    ('computadora', computadora),
  ]) {
    testWidgets(
      'en $nombre, no se consiguió: devuelve todo y el Corte lo resta',
      (tester) async {
        await abrir(
          tester,
          dueno,
          anticipo: '1470',
          fondo: '200',
          tamano: tamano,
        );
        await irACancelar(tester);
        expect(sePuede(tester, 'Cancelar Encargo'), isFalse);
        expect(dato('Anticipo que dejó', 'Q1,470.00'), findsOneWidget);
        await tocar(tester, 'No se consiguió');
        expect(find.text('Devuélvale Q1,470.00 completos.'), findsOneWidget);
        // Siempre se devuelve: no hay otra opción.
        expect(find.text('Quedárnoslo'), findsNothing);
        await tocar(tester, 'Cancelar Encargo');

        expect(find.text('Encargo cancelado'), findsOneWidget);
        expect(find.text('Cancelado'), findsWidgets);
        expect(find.textContaining('No se consiguió · Ana'), findsOneWidget);
        expect(find.text('Ya entró a Existencias'), findsOneWidget);
        expect(find.text('Entregar y cobrar'), findsNothing);

        await tester.pump(const Duration(seconds: 5)); // se quita el aviso
        await tester.pumpAndSettle();
        await tocar(tester, 'Inicio');
        await tocar(tester, 'Corte de caja');
        await escribir(tester, 'Efectivo contado', '200');
        await tocar(tester, 'Guardar Corte');
        expect(find.text('Cuadra'), findsOneWidget);
        expect(dato('Anticipos devueltos', '−Q1,470.00'), findsOneWidget);
        expect(dato('Ventas', 'Q0.00'), findsOneWidget);
      },
    );
  }

  testWidgets('ya no lo quiere: hay que decir qué pasa con el Anticipo', (
    tester,
  ) async {
    await abrir(tester, dueno, anticipo: '100');
    await irACancelar(tester);
    await tocar(tester, 'El Cliente ya no lo quiere');
    expect(sePuede(tester, 'Cancelar Encargo'), isFalse);
    await tocar(tester, 'Quedárnoslo');
    await tocar(tester, 'Cancelar Encargo');

    expect(dato('La tienda se quedó el Anticipo', 'Q100.00'), findsOneWidget);
    expect(caja.turnos.abierto!.esperado, d('100'));
  });

  testWidgets('pagado con tarjeta: se devuelve como lo pagó o en efectivo', (
    tester,
  ) async {
    await abrir(
      tester,
      dueno,
      anticipo: '100',
      fondo: '300',
      metodo: MetodoDePago.tarjeta,
    );
    await irACancelar(tester);
    await tocar(tester, 'No se consiguió');
    expect(dato('Tarjeta', 'Q100.00'), findsOneWidget);
    await tocar(tester, 'Todo en efectivo');
    await tocar(tester, 'Cancelar Encargo');

    expect(caja.turnos.abierto!.esperado, d('200'));
  });

  testWidgets('a favor: se ve en el inicio y paga el Anticipo de otro', (
    tester,
  ) async {
    await abrir(tester, dueno, anticipo: '100');
    await irACancelar(tester);
    await tocar(tester, 'El Cliente ya no lo quiere');
    await tocar(tester, 'Dejarlo a favor');
    await tocar(tester, 'Cancelar Encargo');
    expect(find.text('Pasó a Saldo a favor'), findsOneWidget);
    expect(caja.turnos.abierto!.esperado, d('100'));

    api.anotados = [
      ...api.anotados,
      Encargo(
        id: 'e2',
        clienteId: 'c1',
        anotadoEn: DateTime.utc(2027, 1, 10),
        lineas: [
          LineaDeEncargo(
            id: 'l2',
            descripcion: 'Mesa',
            cantidad: Decimal.one,
            precio: d('400'),
          ),
        ],
      ),
    ];
    await caja.sincronizar();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tocar(tester, 'Inicio');
    expect(find.text('Saldo a favor de Clientes'), findsOneWidget);
    expect(find.text('Tiene Q100.00 de Saldo a favor.'), findsOneWidget);
    await tocar(tester, 'Encargos');
    await tocar(tester, 'Marta Pérez');
    await tocar(tester, 'Recibir Anticipo');
    await escribir(tester, 'Monto', '100.01');
    await tocar(tester, 'Saldo a favor');
    expect(find.text('Solo tiene Q100.00 a favor.'), findsOneWidget);
    expect(sePuede(tester, 'Guardar Anticipo'), isFalse);
    await escribir(tester, 'Monto', '100');
    await tocar(tester, 'Guardar Anticipo');

    expect(find.text('Este documento no es una factura'), findsOneWidget);
    await tocar(tester, 'Cerrar');
    expect(dato('Falta', 'Q300.00'), findsOneWidget);
    expect(caja.turnos.abierto!.esperado, d('100'));
    expect(caja.encargos.cliente('c1')!.saldo, Decimal.zero);
  });

  testWidgets('el Cajero no cancela uno con Anticipo: se le dice quién puede', (
    tester,
  ) async {
    await abrir(tester, cajero, anticipo: '100');
    await irACancelar(tester);

    expect(
      find.text(
        'El Cliente dejó dinero en este Encargo. Solo el Dueño puede cancelarlo.',
      ),
      findsOneWidget,
    );
    expect(find.text('No se consiguió'), findsNothing);
  });

  testWidgets('el Cajero sí cancela uno sin Anticipo, sin ver costos', (
    tester,
  ) async {
    await abrir(tester, cajero);
    await irACancelar(tester);
    expect(find.text('Anticipo que dejó'), findsNothing);
    await tocar(tester, 'El Cliente ya no lo quiere');
    await tocar(tester, 'Cancelar Encargo');

    expect(find.text('Cancelado'), findsWidgets);
    expect(find.textContaining('777'), findsNothing);
  });

  testWidgets('sin conexión dice que necesita internet y no cambia nada', (
    tester,
  ) async {
    await abrir(tester, dueno, anticipo: '100');
    await irACancelar(tester);
    await tocar(tester, 'No se consiguió');
    api.conectada = false;
    await tocar(tester, 'Cancelar Encargo');

    expect(find.textContaining('internet'), findsWidgets);
    expect(sePuede(tester, 'Cancelar Encargo'), isTrue);
    expect(caja.encargos.lista.single.abierto, isTrue);
  });

  testWidgets('se perdió la respuesta: avisa que no entregue dinero', (
    tester,
  ) async {
    await abrir(tester, dueno, anticipo: '100');
    await irACancelar(tester);
    await tocar(tester, 'No se consiguió');
    api.pierdeCancelaciones = true;
    await tocar(tester, 'Cancelar Encargo');

    expect(find.textContaining('No entregue dinero todavía'), findsOneWidget);
    expect(find.text('Recibir Anticipo'), findsNothing);
    expect(find.text('Entregar y cobrar'), findsNothing);
    api.pierdeCancelaciones = false;
    await tocar(tester, 'Reintentar');

    expect(find.textContaining('No entregue dinero todavía'), findsNothing);
    expect(find.text('Cancelado'), findsWidgets);
    expect(caja.turnos.abierto!.esperado, Decimal.zero);
  });

  testWidgets('lo que no se hizo se avisa y se quita', (tester) async {
    await abrir(tester, dueno, anticipo: '100');
    api.pierdeCancelaciones = true;
    await caja.cancelaciones.cancelar(
      caja.encargos.lista.single,
      motivo: MotivoDeCancelar.noSeConsiguio,
      destino: DestinoDelAnticipo.devolver,
    );
    await tester.pumpAndSettle();
    api.rechazosDeCola[caja.cancelaciones.porConfirmar('e1')!.id] =
        'encargo_cambio';
    api.pierdeCancelaciones = false;
    await caja.sincronizar();
    await tester.pumpAndSettle();

    expect(find.text('1 cambio de un Encargo no se hizo.'), findsOneWidget);
    await tocar(tester, 'Ver');
    expect(
      find.text('Cancelar Encargo · Marta Pérez · Q100.00'),
      findsOneWidget,
    );
    await tocar(tester, 'Entendido');
    await tocar(tester, 'Cerrar');
    expect(find.text('1 cambio de un Encargo no se hizo.'), findsNothing);
  });

  testWidgets('con Encargos apagada, el Saldo a favor se sigue viendo', (
    tester,
  ) async {
    await abrir(tester, dueno, anticipo: '100');
    await caja.cancelaciones.cancelar(
      caja.encargos.lista.single,
      motivo: MotivoDeCancelar.yaNoLoQuiere,
      destino: DestinoDelAnticipo.aFavor,
    );
    api.encendidas = {};
    await caja.sincronizar();
    await tester.pumpAndSettle();

    expect(find.text('Encargos'), findsNothing);
    expect(find.text('Tiene Q100.00 de Saldo a favor.'), findsOneWidget);
  });
}
