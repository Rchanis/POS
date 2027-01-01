import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/revision_de_precios.dart';
import 'package:sqlite3/sqlite3.dart';

import 'api_falsa.dart';

Decimal d(String monto) => Decimal.parse(monto);

/// La Revisión de precios en el motor de la Caja.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  LineaDeEncargo linea(
    String id,
    String cosa, {
    String cantidad = '2',
    String? productoId,
    String? costo,
    EstadoDeLinea estado = EstadoDeLinea.pendiente,
  }) => LineaDeEncargo(
    id: id,
    descripcion: cosa,
    productoId: productoId,
    cantidad: d(cantidad),
    precio: d('150'),
    costoEstimado: costo == null ? null : d(costo),
    estado: estado,
  );

  Encargo encargo(List<LineaDeEncargo> lineas) => Encargo(
    id: 'e1',
    clienteId: 'c1',
    anotadoEn: DateTime.utc(2026, 12, 30),
    lineas: lineas,
  );

  setUp(() {
    api = ApiFalsa()
      ..encendidas = {Funcion.encargos, Funcion.compras}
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
      ..loQueHay = [Existencias(productoId: 'cafe', cantidad: d('1'))]
      ..minimos = {'cafe': d('2')}
      ..anotados = [
        encargo([
          linea('l1', 'Café', productoId: 'cafe', costo: '100'),
          linea('l2', 'Silla', costo: '285.10'),
          linea('l3', 'Mesa'),
        ]),
      ];
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  CosaPorComprar cosa(String lineaId) =>
      caja.compras.cosas.singleWhere((c) => c.cosa.lineaId == lineaId);

  Future<void> pagar(
    String lineaId,
    String? precio, {
    String? proveedorId = 'ps',
  }) => caja.compras.comprar(
    cosa(lineaId),
    cantidad: cosa(lineaId).cantidad,
    proveedorId: proveedorId,
    precio: precio == null ? null : d(precio),
  );

  LineaDeEncargo cafe() => caja.encargos.lista.single.lineas.first;

  test('dice cualquier cambio y su monto, hacia arriba o hacia abajo', () {
    Revision con(String? pagado, String? anterior) => Revision(
      cantidad: d('2'),
      precioDeVenta: d('150'),
      pagado: pagado == null ? null : d(pagado),
      anterior: anterior == null ? null : d(anterior),
    );

    expect(con('131', '124.95').cambio, d('6.05'));
    expect(con('124.94', '124.95').cambio, d('-0.01'));
    expect(con('124.95', '124.95').cambio, Decimal.zero);
    expect(con('131', null).cambio, isNull, reason: 'nada con qué comparar');
    expect(con(null, '124.95').cambio, isNull, reason: 'falta el precio');
  });

  test('la ganancia es por toda la Cantidad, exacta, y puede ser pérdida', () {
    Revision con(String cantidad, String? pagado) => Revision(
      cantidad: d(cantidad),
      precioDeVenta: d('150'),
      pagado: pagado == null ? null : d(pagado),
    );

    expect(con('2', '131').ganancia, d('38'));
    expect(con('2', '131').gananciaCon(d('158')), d('54'));
    expect(con('3', '149.90').ganancia, d('0.30'));
    expect(con('2.5', '160.10').ganancia, d('-25.25'));
    expect(con('2', null).ganancia, isNull, reason: 'falta, no es cero');
  });

  test(
    'compara con el último precio donde se compró o con el costo estimado',
    () async {
      await caja.entrar(dueno);
      await pagar('l1', '131');
      await pagar('l2', '285.10');
      await pagar('l3', '400');

      expect(cosa('l1').revision.cambio, d('6.05'));
      expect(cosa('l1').referencia, Referencia.ultimoPrecio);
      expect(cosa('l2').revision.cambio, Decimal.zero);
      expect(cosa('l2').referencia, Referencia.costoEstimado);
      expect(cosa('l3').revision.cambio, isNull);
      expect(cosa('l3').referencia, isNull);

      // En el otro Proveedor nunca se ha comprado.
      await pagar('l1', '131', proveedorId: 'pb');
      expect(cosa('l1').revision.cambio, d('31'));
      expect(cosa('l1').referencia, Referencia.costoEstimado);
    },
  );

  test('lo de la tienda se compara con su precio de venta', () async {
    api.anotados = [
      encargo([
        linea(
          'l1',
          'Café',
          productoId: 'cafe',
          estado: EstadoDeLinea.cancelado,
        ),
        linea('l2', 'Silla', estado: EstadoDeLinea.cancelado),
      ]),
    ];
    for (final id in ['l1', 'l2']) {
      api.delViaje[cosaDeEncargo('e1', id)] = LineaDelViaje(
        cosaDeEncargo('e1', id),
        marca: Marca(EstadoEnLista.comprado, precio: d('131')),
      );
    }
    await caja.entrar(dueno);
    final deLaTienda = caja.compras.cosas.singleWhere((c) => c.linea == null);

    expect(
      (deLaTienda.precioDeVenta, deLaTienda.delCliente),
      (d('155'), false),
    );
    // Canceladas: ahora son para la tienda.
    expect(
      (cosa('l1').precioDeVenta, cosa('l1').delCliente),
      (d('155'), false),
    );
    expect(
      (cosa('l2').precioDeVenta, cosa('l2').delCliente),
      (d('150'), false),
    );
  });

  test('escribir lo que costó no cambia el precio al Cliente', () async {
    await caja.entrar(dueno);
    await pagar('l1', '500');
    await caja.sincronizar();

    expect(cafe().precio, d('150'));
    expect(cafe().cambios, isEmpty);
    expect(api.anotados.single.lineas.first.cambios, isEmpty);
  });

  test('un precio pagado que perdió contra otro más nuevo se dice y se puede repetir', () async {
    await caja.entrar(dueno);
    api.conectada = false;
    await pagar('l1', '131');
    await pumpEventQueue();
    api
      ..conectada = true
      ..aplicarALaLista(
        'otro',
        CambioDeLista(
          cosa: cosaDeEncargo('e1', 'l1'),
          en: DateTime.now().toUtc().add(const Duration(minutes: 1)),
          marca: Marca(
            EstadoEnLista.comprado,
            proveedorId: 'ps',
            precio: d('129'),
          ),
        ),
      );
    await caja.sincronizar();

    final fallido = caja.compras.rechazados.single;
    expect(fallido.op.rechazo, 'otro_precio_mas_nuevo');
    expect(cosa('l1').precio, d('129'));

    await caja.compras.reintentar(fallido);

    expect(cosa('l1').precio, d('131'));
    expect(caja.compras.rechazados, isEmpty);
  });

  group('un precio propuesto', () {
    test('sigue ahí al cerrar la app, sin cambiar el precio', () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final ruta = '${carpeta.path}/caja.db';
      var disco = BaseLocalSqlite.enArchivo(ruta);
      caja = Caja(api: api, base: disco);
      await caja.entrar(dueno);
      caja.encargos.proponer(cafe(), d('158'));
      disco.cerrar();

      api.conectada = false;
      disco = BaseLocalSqlite.enArchivo(ruta);
      addTearDown(disco.cerrar);
      caja = Caja(api: api, base: disco);
      await caja.entrar(dueno);

      final propuesto = caja.encargos.propuesto(cafe())!;
      expect((propuesto.precio, propuesto.sobre), (d('158'), d('150')));
      expect(cafe().precio, d('150'));
      expect(api.anotados.single.lineas.first.precio, d('150'));

      caja.encargos.proponer(cafe(), null);
      expect(caja.encargos.propuesto(cafe()), isNull);
    });

    test('se quita al guardar el precio', () async {
      await caja.entrar(dueno);
      caja.encargos.proponer(cafe(), d('158'));

      await caja.encargos.cambiarPrecio('e1', cafe(), d('158'));

      expect(cafe().precio, d('158'));
      expect(caja.encargos.propuesto(cafe()), isNull);
    });

    test(
      'se queda si no hay conexión o si otro cambió el precio antes',
      () async {
        await caja.entrar(dueno);
        final visto = cafe();
        caja.encargos.proponer(visto, d('158'));
        api.conectada = false;
        await expectLater(
          caja.encargos.cambiarPrecio('e1', visto, d('158')),
          throwsA(isA<SinConexion>()),
        );
        api.conectada = true;
        await api.cambiarPrecio(dueno, 'e1', 'l1', d('152'), d('150'));

        await expectLater(
          caja.encargos.cambiarPrecio('e1', visto, d('158')),
          throwsA(
            isA<Rechazo>().having(
              (r) => r.codigo,
              'código',
              'precio_ya_cambio',
            ),
          ),
        );
        await caja.sincronizar();

        expect(cafe().precio, d('152'));
        expect(cafe().cambios, hasLength(1));
        expect(caja.encargos.propuesto(cafe())!.sobre, d('150'));
        await caja.encargos.cambiarPrecio('e1', cafe(), d('158'));
        expect(cafe().cambios.map((c) => c.antes), [d('150'), d('152')]);
      },
    );

    test('no se le guarda ni se le muestra a un Cajero', () async {
      final carpeta = Directory.systemTemp.createTempSync('pos');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final disco = BaseLocalSqlite.enArchivo('${carpeta.path}/caja.db');
      addTearDown(disco.cerrar);
      caja = Caja(api: api, base: disco);
      await caja.entrar(cajero);
      expect(caja.compras.cosas, isEmpty);
      final crudo = sqlite3.open('${carpeta.path}/caja.db');
      addTearDown(crudo.close);
      expect(
        crudo.select('select datos from copia').join(),
        allOf(isNot(contains('285.1')), isNot(contains('124.95'))),
      );

      caja.salir();
      await caja.entrar(dueno);
      caja.encargos.proponer(cafe(), d('158'));
      caja.salir();
      await caja.entrar(cajero);
      expect(caja.encargos.propuesto(cafe()), isNull);
    });
  });
}
