import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/base_local.dart';
import 'package:pos/caja/caja.dart';

import 'api_falsa.dart';

/// Motor de la Caja, debajo de la pantalla, con una API falsa y una base local en memoria.
void main() {
  late ApiFalsa api;
  late BaseLocal base;
  late Caja caja;

  setUp(() {
    api = ApiFalsa();
    base = BaseLocalSqlite.enMemoria();
    caja = Caja(api: api, base: base);
  });

  tearDown(() => base.cerrar());

  test('en un Negocio nuevo ninguna Función está encendida', () async {
    await caja.entrar(dueno);

    expect(caja.configuracion!.negocio, 'Mi Tienda');
    expect(Funcion.values.where(caja.encendida), isEmpty);
  });

  test('lo que enciende el Dueño se ve en seguida en su Caja', () async {
    await caja.entrar(dueno);
    var avisos = 0;
    caja.addListener(() => avisos++);

    await caja.cambiarFuncion(Funcion.encargos, true);

    expect(caja.encendida(Funcion.encargos), isTrue);
    expect(avisos, greaterThan(0));
  });

  test('otra Caja lo recibe en su siguiente bajada', () async {
    await caja.entrar(cajero);

    api.encendidas = {Funcion.compras};
    await caja.sincronizar();

    expect(caja.encendida(Funcion.compras), isTrue);
  });

  test('sin conexión abre con la última configuración que bajó', () async {
    api.encendidas = {Funcion.encargos};
    await caja.usuarios();
    await caja.entrar(cajero);
    api.conectada = false;

    final otraVez = Caja(api: api, base: base);
    expect(await otraVez.usuarios(), [dueno, cajero]);
    await otraVez.entrar(cajero);

    expect(otraVez.sinConexion, isTrue);
    expect(otraVez.encendida(Funcion.encargos), isTrue);
    expect(otraVez.encendida(Funcion.compras), isFalse);
  });

  test('la primera vez pide conexión y no entra', () async {
    api.conectada = false;

    await expectLater(caja.entrar(dueno), throwsA(isA<SinConexion>()));

    expect(caja.usuario, isNull);
  });

  test('cambiar una Función pide conexión y no cambia nada', () async {
    await caja.entrar(dueno);
    api.conectada = false;

    await expectLater(
      caja.cambiarFuncion(Funcion.encargos, true),
      throwsA(isA<SinConexion>()),
    );

    expect(caja.encendida(Funcion.encargos), isFalse);
  });

  test('una bajada vieja que llega tarde no pisa a la nueva', () async {
    await caja.entrar(dueno);
    final tarde = Completer<void>();
    api.demora = tarde.future;
    final vieja = caja.sincronizar();
    api.demora = null;

    await caja.cambiarFuncion(Funcion.encargos, true);
    tarde.complete();
    await vieja;

    expect(caja.encendida(Funcion.encargos), isTrue);
  });

  test('salir olvida al Usuario', () async {
    await caja.entrar(dueno);

    caja.salir();

    expect(caja.usuario, isNull);
    expect(caja.configuracion, isNull);
  });
}
