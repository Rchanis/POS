import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/inventario.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/precio_confirmado.dart';
import 'package:pos/caja/revision_de_precios.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// Los precios confirmados con el Proveedor y la dirección para buscarlos, en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  LineaDeEncargo linea(String id, String que, {String? productoId}) =>
      LineaDeEncargo(
        id: id,
        descripcion: que,
        productoId: productoId,
        cantidad: d('2'),
        precio: d('150'),
        costoEstimado: d('100'),
      );

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {...Funcion.values}
      ..catalogo = [Producto(id: 'cafe', nombre: 'Café', precio: d('155'))]
      ..susProveedores = [
        const Proveedor(id: 'pb', nombre: 'PriceSmart empresas'),
        const Proveedor(id: 'ps', nombre: 'PriceSmart socio'),
      ]
      ..deProductos = [
        ProveedorDeProducto(
          productoId: 'cafe',
          proveedorId: 'ps',
          habitual: true,
          ultimoPrecio: d('124.95'),
          ultimoPrecioFecha: DateTime(2026, 12, 20),
        ),
      ]
      ..minimos = {'cafe': d('2')}
      ..anotados = [
        Encargo(
          id: 'e1',
          clienteId: 'c1',
          anotadoEn: DateTime.utc(2026, 12, 30),
          lineas: [
            linea('l1', 'Café', productoId: 'cafe'),
            linea('l2', 'Silla'),
          ],
        ),
      ];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  final cafe = cosaDeLaTienda('cafe');
  final silla = cosaDeEncargo('e1', 'l2');

  /// El Café del Encargo ("l1") o el de la tienda (nulo).
  CosaPorComprar cosa(String? lineaId) =>
      caja.compras.cosas.singleWhere((c) => c.cosa.lineaId == lineaId);

  (String?, Referencia?) anterior(String? lineaId) =>
      (cosa(lineaId).precioAnterior?.toString(), cosa(lineaId).referencia);

  Future<void> comprar(
    String? lineaId,
    String? precio, {
    String proveedorId = 'ps',
  }) => caja.compras.comprar(
    cosa(lineaId),
    cantidad: d('2'),
    proveedorId: proveedorId,
    precio: precio == null ? null : d(precio),
  );

  Future<void> confirmar(Cosa cosa, String precio, [String en = 'ps']) =>
      caja.confirmados.confirmar(cosa, en, d(precio));

  String? vigente(Cosa cosa, [String en = 'ps']) =>
      caja.confirmados.vigente(cosa, en)?.precio.toString();

  final casos = jsonDecode(
    File('../ejemplos/busqueda.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  test('la dirección es https y el código no puede cambiar el servidor', () {
    for (final direccion in casos['validas'] as List) {
      expect(busquedaValida(direccion as String), isTrue, reason: direccion);
    }
    for (final direccion in casos['invalidas'] as List) {
      expect(busquedaValida(direccion as String), isFalse, reason: direccion);
      expect(
        enlaceDeBusqueda(direccion, '123'),
        isNull,
        reason: 'aunque ya estuviera guardada: $direccion',
      );
    }
    expect(busquedaValida('https://a.com/{codigo}${'a' * 500}'), isFalse);
  });

  test('el código va escapado, con sus ceros, y no agrega nada', () {
    for (final caso in (casos['armadas'] as List).cast<Map>()) {
      final enlace = enlaceDeBusqueda(
        caso['direccion'] as String,
        caso['codigo'] as String,
      );
      expect('${enlace ?? ''}', caso['enlace'] ?? '', reason: '$caso');
      if (enlace == null) continue;
      final uno = enlaceDeBusqueda(caso['direccion'] as String, '1')!;
      expect(
        (enlace.scheme, enlace.authority, enlace.fragment),
        (uno.scheme, uno.authority, uno.fragment),
      );
      expect(enlace.pathSegments.length, uno.pathSegments.length);
      expect(enlace.queryParametersAll.keys, uno.queryParametersAll.keys);
      expect(
        [...enlace.pathSegments, ...enlace.queryParameters.values],
        contains(caso['codigo']),
        reason: 'el Proveedor recibe el código tal cual',
      );
    }
  });

  test('propone la de PriceSmart solo por el nombre', () {
    const suya = 'https://www.pricesmart.com/es-gt/producto/x/{codigo}';
    expect(busquedaPropuesta('PriceSmart socio'), suya);
    expect(busquedaPropuesta(' PRICE SMART empresas'), suya);
    expect(busquedaPropuesta('Mayoreo'), isNull);
    expect(busquedaValida(suya), isTrue);
  });

  test(
    'lo confirmado se usa antes que el último precio y el estimado',
    () async {
      await caja.entrar(dueno);
      expect(anterior('l1'), ('124.95', Referencia.ultimoPrecio));
      expect(anterior('l2'), ('100', Referencia.costoEstimado));

      await confirmar(cafe, '130.10');
      await confirmar(silla, '99.99');
      await caja.compras.planear(
        cosa('l2'),
        cantidad: d('2'),
        proveedorId: 'ps',
      );

      for (final (id, precio) in [
        ('l1', '130.1'),
        (null, '130.1'),
        ('l2', '99.99'),
      ]) {
        expect(anterior(id), (precio, Referencia.confirmado));
        expect(cosa(id).confirmado!.en, isNotNull);
      }
      // Ni el último precio, ni el estimado, ni otro Proveedor.
      expect(api.deProductos.single.ultimoPrecio, d('124.95'));
      expect(cosa('l2').linea!.costoEstimado, d('100'));
      expect(vigente(cafe, 'pb'), isNull);
    },
  );

  test('la compra se compara con lo confirmado antes de ella', () async {
    await caja.entrar(dueno);
    await confirmar(cafe, '130');
    await comprar('l1', '140');

    expect(anterior('l1'), ('130', Referencia.confirmado));
    expect(cosa('l1').revision.cambio, d('10'));
    expect(vigente(cafe), isNull, reason: 'ya se registró lo pagado');
    expect(anterior(null), ('124.95', Referencia.ultimoPrecio));
    // Otra compra de lo mismo en este Viaje también es de después de confirmar.
    await comprar(null, '141');
    expect(anterior(null), ('130', Referencia.confirmado));

    // Lo confirmado después es para la próxima vez.
    await confirmar(cafe, '150');
    expect(vigente(cafe), '150');
    expect(anterior('l1'), ('130', Referencia.confirmado));
    // Corregir el precio no la vuelve una compra nueva.
    await comprar('l1', '139');
    expect(anterior('l1'), ('130', Referencia.confirmado));
    expect(vigente(cafe), '150');
  });

  test(
    'sin precio pagado, o si se deshace la compra, se sigue usando',
    () async {
      await caja.entrar(dueno);
      await confirmar(cafe, '130');

      await comprar('l1', null);
      expect(vigente(cafe), '130');
      await comprar('l1', '140');
      expect(vigente(cafe), isNull);
      await comprar('l1', '140', proveedorId: 'pb');
      expect(vigente(cafe), '130', reason: 'se pagó en otro Proveedor');
      expect(anterior('l1'), ('100', Referencia.costoEstimado));
      await comprar('l1', '140');
      expect(vigente(cafe), isNull);
      await caja.compras.regresar(cosa('l1'));
      expect(vigente(cafe), '130');
    },
  );

  test('sin conexión se usa lo que bajó y lo comprado aquí', () async {
    await caja.entrar(dueno);
    await confirmar(cafe, '130');
    api.conectada = false;
    await caja.sincronizar();

    await comprar('l1', '140');
    expect(anterior('l1'), ('130', Referencia.confirmado));
    expect(vigente(cafe), isNull);
    await expectLater(confirmar(cafe, '150'), throwsA(isA<SinConexion>()));

    // Al abrir la app otra vez sigue igual.
    final otra = Caja(api: api, base: base);
    await otra.entrar(dueno);
    expect(
      otra.compras.cosas.firstWhere((c) => c.cosa.lineaId == 'l1').referencia,
      Referencia.confirmado,
    );
    expect(otra.confirmados.vigente(cafe, 'ps'), isNull);
  });

  test('lo que sube tarde no quita lo que se confirmó después', () async {
    await caja.entrar(dueno);
    await confirmar(cafe, '130');
    api.conectada = false;
    await caja.sincronizar();
    await comprar('l1', '140');

    // Mientras, otro dispositivo confirma.
    api
      ..conectada = true
      ..confirmados = [
        ...api.confirmados,
        PrecioConfirmado(
          cosa: cafe,
          proveedorId: 'ps',
          precio: d('150'),
          en: DateTime.now().toUtc(),
        ),
      ];
    await caja.sincronizar();

    expect(vigente(cafe), '150');
    expect(anterior('l1'), ('130', Referencia.confirmado));
  });

  test('se compara con el que dicen los ejemplos', () {
    final ejemplos = jsonDecode(
      File('../ejemplos/precio-confirmado.json').readAsStringSync(),
    ) as List;
    expect(ejemplos, isNotEmpty);
    for (final e in ejemplos.cast<Map<String, dynamic>>()) {
      final confirmados = [
        for (final c in (e['confirmados'] as List).cast<Map<String, dynamic>>())
          PrecioConfirmado(
            cosa: cafe,
            proveedorId: 'ps',
            precio: d(c['precio'] as String),
            en: DateTime.parse(c['en'] as String),
            hasta: DateTime.tryParse(c['hasta'] as String? ?? ''),
          ),
      ];
      final esperado = e['seComparaCon'] as String?;
      expect(
        PrecioConfirmado.alComprar(
          confirmados,
          DateTime.parse(e['compradoEn'] as String),
        )?.precio,
        esperado == null ? null : d(esperado),
        reason: e['caso'] as String,
      );
    }
  });

  test('decir después dónde se compró no la vuelve una compra nueva', () {
    final en = DateTime.utc(2026, 12, 30, 16);
    LineaDelViaje comprada(LineaDelViaje antes, int horas, String? donde) =>
        antes.con(
          CambioDeLista(
            cosa: cafe,
            en: en.add(Duration(hours: horas)),
            marca: Marca(EstadoEnLista.comprado, proveedorId: donde),
          ),
        );
    final sinDecir = comprada(LineaDelViaje(cafe), 0, null);
    final dicho = comprada(sinDecir, 1, 'ps');
    expect(dicho.compradoEn, en);
    expect(
      comprada(dicho, 2, 'pb').compradoEn,
      en.add(const Duration(hours: 2)),
    );
  });

  test('una Entrada baja enseguida lo que dejó de usarse', () async {
    await caja.entrar(dueno);
    await confirmar(cafe, '130');
    // El servidor lo cierra al registrar la Entrada.
    api.confirmados = [
      PrecioConfirmado(
        cosa: cafe,
        proveedorId: 'ps',
        precio: d('130'),
        en: DateTime.utc(2026, 12, 30),
        hasta: DateTime.utc(2026, 12, 31),
      ),
    ];
    await caja.inventario.registrar(BorradorDeEntrada()..proveedorId = 'ps');
    await pumpEventQueue();
    expect(vigente(cafe), isNull);
  });

  test('lo que dejó de usarse solo cuenta para lo comprado antes', () async {
    final en = DateTime.utc(2026, 12, 30, 16);
    api.confirmados = [
      PrecioConfirmado(
        cosa: cafe,
        proveedorId: 'ps',
        precio: d('130'),
        en: en,
        hasta: en.add(const Duration(hours: 2)),
      ),
    ];
    for (final (id, horas) in [('l1', 1), ('l2', 3)]) {
      api.delViaje[cosaDeEncargo(
        'e1',
        id,
      )] = LineaDelViaje(cosaDeEncargo('e1', id)).con(
        CambioDeLista(
          cosa: cosaDeEncargo('e1', id),
          en: en.add(Duration(hours: horas)),
          marca: Marca(
            EstadoEnLista.comprado,
            proveedorId: 'ps',
            precio: d('140'),
          ),
        ),
      );
    }
    await caja.entrar(dueno);

    expect(vigente(cafe), isNull);
    expect(anterior('l1'), ('130', Referencia.confirmado));
    expect(anterior(null), ('124.95', Referencia.ultimoPrecio));
  });

  test(
    'con un reloj atrasado la compra va después de lo que se veía',
    () async {
      await caja.entrar(dueno);
      api.adelanto = const Duration(minutes: 5);
      await confirmar(cafe, '130');
      await comprar('l1', '140');

      expect(anterior('l1'), ('130', Referencia.confirmado));
      expect(vigente(cafe), isNull);
    },
  );

  test('ni el Cajero ni con la Función apagada se ve nada', () async {
    await caja.entrar(dueno);
    await confirmar(cafe, '130');
    await caja.cambiarFuncion(Funcion.codigosDelProveedor, false);

    expect(vigente(cafe), isNull);
    expect(anterior('l1'), ('124.95', Referencia.ultimoPrecio));
    await caja.cambiarFuncion(Funcion.codigosDelProveedor, true);
    await caja.sincronizar();
    expect(vigente(cafe), '130');

    await caja.entrar(cajero);
    expect(vigente(cafe), isNull);
  });
}
