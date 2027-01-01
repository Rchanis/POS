import 'package:decimal/decimal.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/dinero_del_viaje.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/revision_de_precios.dart';
import 'package:pos/caja/viaje.dart';

/// Lo de recibir el Viaje de ApiFalsa. Las reglas finas se prueban en el servidor.
mixin ApiDeViajeFalsa implements ApiDeViaje {
  bool get conectada;
  bool get pierdeRespuestas;
  Set<Funcion> get encendidas;
  List<Producto> get catalogo;
  List<Encargo> get anotados;
  set anotados(List<Encargo> encargos);
  Map<Cosa, LineaDelViaje> get delViaje;
  Set<Cosa> get yaEntraron;
  String? get viajeId;
  set viajeId(String? id);
  List<Entrada> get registradas;
  List<SinCosto> get faltanCostos;
  set faltanCostos(List<SinCosto> lineas);
  void recordarViaje(String id, DateTime llegoEl, List<CosaRecibida> cosas);

  /// Por Viaje cerrado: lo que vio quien lo cerró.
  final cerrados = <String, String>{};

  /// Las fechas con que se pidió cerrar, también lo repetido y lo rechazado.
  final llegadasPedidas = <DateTime>[];

  /// Lo que se espera antes de contestar que llegó.
  Future<void>? demoraDeViaje;

  CosaPorLlegar _porLlegar(LineaDelViaje linea) {
    final (:encargoId, :lineaId, :productoId) = linea.cosa;
    if (productoId != null) {
      return CosaPorLlegar(
        nombre: catalogo.firstWhere((p) => p.id == productoId).nombre,
        cantidad: linea.marca!.cantidad!,
        destino: Destino.existencias,
        productoId: productoId,
        costo: linea.marca!.precio,
      );
    }
    final deEncargo = anotados
        .firstWhere((e) => e.id == encargoId)
        .lineas
        .firstWhere((l) => l.id == lineaId);
    return CosaPorLlegar(
      nombre: deEncargo.descripcion,
      cantidad: deEncargo.cantidad,
      destino: switch (deEncargo.estado) {
        EstadoDeLinea.cancelado => Destino.existencias,
        EstadoDeLinea.tienda || EstadoDeLinea.entregado => Destino.yaEstaba,
        _ => Destino.apartado,
      },
      encargoId: encargoId,
      productoId: deEncargo.productoId,
      costo: linea.marca!.precio,
    );
  }

  Iterable<LineaDelViaje> get _compradas =>
      delViaje.values.where((l) => l.comprada);

  @override
  Future<ViajePorLlegar> porLlegar(Usuario usuario) async {
    _revisarViaje(usuario);
    return ViajePorLlegar(
      viajeId: viajeId,
      visto: [for (final l in _compradas) '${l.cosa} ${l.marca!.aJson()}']
          .join('\n'),
      cosas: [for (final l in _compradas) _porLlegar(l)],
    );
  }

  @override
  Future<void> llego(
    Usuario usuario,
    ViajePorLlegar viaje,
    DateTime fecha,
  ) async {
    _revisarViaje(usuario);
    llegadasPedidas.add(fecha);
    await demoraDeViaje;
    if (cerrados[viaje.viajeId] case final visto?) {
      if (visto != viaje.visto) throw const Rechazo('viaje_ya_cerrado');
      return;
    }
    if (_compradas.isEmpty) throw const Rechazo('nada_en_camino');
    final ahora = await porLlegar(usuario);
    if (ahora.visto != viaje.visto) throw const Rechazo('viaje_cambio');
    _cerrar(viaje.viajeId!, ahora, fecha);
    if (pierdeRespuestas) throw const SinConexion();
  }

  void _cerrar(String id, ViajePorLlegar viaje, DateTime fecha) {
    cerrados[id] = viaje.visto;
    recordarViaje(id, fecha, [
      for (final (i, l) in _compradas.indexed)
        CosaRecibida(
          nombre: viaje.cosas[i].nombre,
          paraLaTienda: viaje.cosas[i].destino == Destino.existencias,
          revision: Revision(
            cantidad: viaje.cosas[i].cantidad,
            precioDeVenta: _precioDeVenta(l.cosa),
            pagado: viaje.cosas[i].costo,
          ),
        ),
    ]);
    yaEntraron.addAll([for (final l in _compradas) l.cosa]);
    final entran = [
      for (final c in viaje.cosas)
        if (c.destino == Destino.existencias) c,
    ];
    if (entran.isNotEmpty) {
      registradas.add(
        Entrada(
          id: id,
          fecha: fecha,
          deQuien: '',
          nota: '',
          lineas: [
            for (final c in entran)
              LineaDeEntrada(
                productoId: c.productoId ?? 'nuevo',
                cantidad: c.cantidad,
                costo: c.costo,
              ),
          ],
        ),
      );
    }
    faltanCostos = [
      ...faltanCostos,
      for (final (i, c) in entran.indexed)
        if (c.costo == null)
          SinCosto(
            nombre: c.nombre,
            cantidad: c.cantidad,
            deQuien: '',
            fecha: fecha,
            entradaId: id,
            numero: i + 1,
          ),
    ];
    anotados = [
      for (final e in anotados)
        e.conLineas([
          for (final l in e.lineas) _llegada(l, cosaDeEncargo(e.id, l.id)),
        ]),
    ];
    delViaje.clear();
    viajeId = 'v${cerrados.length + 1}';
  }

  Decimal _precioDeVenta(Cosa cosa) => cosa.productoId != null
      ? catalogo.firstWhere((p) => p.id == cosa.productoId).precio
      : anotados
            .firstWhere((e) => e.id == cosa.encargoId)
            .lineas
            .firstWhere((l) => l.id == cosa.lineaId)
            .precio;

  LineaDeEncargo _llegada(LineaDeEncargo linea, Cosa cosa) {
    final marca = delViaje[cosa]?.marca;
    if (marca?.estado != EstadoEnLista.comprado ||
        linea.estado != EstadoDeLinea.comprado) {
      return linea;
    }
    return LineaDeEncargo.deJson({
      ...linea.aJson(),
      'estado': 'tienda',
      'costo': marca!.precio?.toString(),
    });
  }

  void _revisarViaje(Usuario usuario) {
    if (!conectada) throw const SinConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    if (!encendidas.contains(Funcion.compras)) {
      throw const Rechazo('funcion_apagada');
    }
  }
}
