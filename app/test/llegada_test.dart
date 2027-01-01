import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/anticipo.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/whatsapp.dart';

import 'api_falsa.dart';

/// "Llegó" en el motor de la Caja, y el enlace para avisar por WhatsApp.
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

  LineaDeEncargo linea(
    String id,
    String precio, {
    String cantidad = '1',
    EstadoDeLinea estado = EstadoDeLinea.pendiente,
  }) => LineaDeEncargo(
    id: id,
    descripcion: 'Cosa $id',
    cantidad: Decimal.parse(cantidad),
    precio: Decimal.parse(precio),
    costoEstimado: Decimal.one,
    estado: estado,
  );

  Encargo encargo(List<LineaDeEncargo> lineas) => Encargo(
    id: 'e1',
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2027, 1, 9, 15),
    lineas: lineas,
  );

  test('marcar una cosa deja abierto lo demás y queda en la Caja', () async {
    api.anotados = [
      encargo([linea('a', '100'), linea('b', '50')]),
    ];
    await caja.entrar(cajero);

    await caja.encargos.marcarLlego('e1', 'a');

    Encargo leido() => caja.encargos.lista.single;
    expect(leido().estado, EstadoDeEncargo.llegoUnaParte);
    expect(leido().enLaTienda.map((l) => l.id), ['a']);
    expect(leido().lineas.first.costoEstimado, isNull);

    await caja.encargos.marcarLlego('e1', 'b');
    expect(leido().estado, EstadoDeEncargo.listo);

    // Sin conexión, la Caja ya sabe qué está apartado.
    api.conectada = false;
    caja = Caja(api: api, base: base);
    await caja.entrar(cajero);
    expect(leido().estado, EstadoDeEncargo.listo);
  });

  test('sin conexión no se marca ni queda en la cola', () async {
    api.anotados = [
      encargo([linea('a', '100')]),
    ];
    await caja.entrar(dueno);
    api.conectada = false;

    await expectLater(
      caja.encargos.marcarLlego('e1', 'a'),
      throwsA(isA<SinConexion>()),
    );

    expect(caja.encargos.lista.single.estado, EstadoDeEncargo.porComprar);
    expect(base.cola('n1'), isEmpty);
  });

  test('lo que falta pagar cuenta solo lo que ya llegó', () {
    final e = encargo([
      linea('a', '342.50', cantidad: '2', estado: EstadoDeLinea.tienda),
      linea('b', '10.25', estado: EstadoDeLinea.tienda),
      linea('c', '1000'),
      linea('d', '1000', estado: EstadoDeLinea.entregado),
      linea('f', '1000', estado: EstadoDeLinea.cancelado),
    ]);

    expect(e.faltaPagarDeLoQueLlego, Decimal.parse('695.25'));

    // Los Anticipos se usan enteros antes de cobrar el resto.
    Encargo con(String monto) => e.conAnticipos([
      Anticipo(
        id: 'a1',
        numero: 'C1-0001',
        monto: Decimal.parse(monto),
        metodo: MetodoDePago.efectivo,
        usuario: 'Luis',
        recibidoEn: DateTime.utc(2027, 1, 9),
        total: e.totalPorEntregar,
        dejado: Decimal.parse(monto),
      ),
    ]);
    expect(con('95.24').faltaPagarDeLoQueLlego, Decimal.parse('600.01'));
    expect(con('800').faltaPagarDeLoQueLlego, Decimal.zero);
  });

  test('el teléfono lleva el código de Guatemala si tiene 8 dígitos', () {
    for (final (escrito, esperado) in [
      ('5555-0101', '50255550101'),
      (' 5555 0101 ', '50255550101'),
      ('+502 5555-0101', '50255550101'),
      ('502 5555 0101', '50255550101'),
      ('00502 5555 0101', '50255550101'),
      ('+1 (555) 555-0101', '15555550101'),
      ('+45 5555 0101', '4555550101'),
      ('', null),
      ('no tiene', null),
      ('555-0101', null),
      ('5555-0101 ext 12', null), // 10 dígitos sin código de país
      ('5555-0101 / 5555-0102', null), // dos teléfonos
      ('0555-5010-1012', null),
    ]) {
      expect(telefonoDeWhatsapp(escrito), esperado, reason: escrito);
    }
  });

  test('el enlace lleva el mensaje completo, sin que se corte', () {
    const mensaje = 'Hola Ñandú & Cía: 2 × "Silla" #3 + 50% ¿sí?\nAdiós 🪑';

    final enlace = enlaceDeWhatsapp('5555-0101', mensaje);

    expect(
      '$enlace',
      startsWith('https://wa.me/50255550101?text=Hola%20%C3%91and%C3%BA%20%26'),
    );
    expect('$enlace', isNot(contains('+')));
    expect(enlace.queryParameters, {'text': mensaje});
    // Sin un teléfono que sirva, WhatsApp pide elegir a quién.
    expect(
      '${enlaceDeWhatsapp('no tiene', 'Hola')}',
      'https://wa.me/?text=Hola',
    );
  });
}
