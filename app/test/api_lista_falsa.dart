import 'package:decimal/decimal.dart';
import 'package:pos/caja/api.dart';
import 'package:pos/caja/api_inventario.dart';
import 'package:pos/caja/codigos_del_proveedor.dart';
import 'package:pos/caja/dinero_del_viaje.dart';
import 'package:pos/caja/encargo.dart';
import 'package:pos/caja/inventario.dart';
import 'package:pos/caja/lista_de_compras.dart';
import 'package:pos/caja/precio_confirmado.dart';

/// Lo de la Lista de compras de ApiFalsa. Las reglas finas se prueban en el servidor.
mixin ApiDeListaFalsa implements ApiDeLista {
  bool get conectada;
  Set<Funcion> get encendidas;
  List<Encargo> get anotados;
  set anotados(List<Encargo> encargos);
  List<Proveedor> get susProveedores;
  List<ProveedorDeProducto> get deProductos;
  List<Existencias> get loQueHay;
  bool get conCodigos;
  Map<String, List<CodigoEnProveedor>> get codigos;
  List<PrecioConfirmado> get confirmados;
  DineroDelViaje dineroDe(String? viajeId);

  Map<String, Decimal> minimos = {};

  /// El abierto.
  String? viajeId;
  final delViaje = <Cosa, LineaDelViaje>{};
  final _aplicados = <String>{};

  /// Lo comprado en los Viajes cerrados.
  final yaEntraron = <Cosa>{};

  /// Los cambios que llegaron por la ruta, en orden.
  final porLaRuta = <CambioDeLista>[];

  /// Cuántas veces se pidió la lista, y quién.
  final pedidosDeLista = <Usuario>[];

  /// Lo que se espera antes de contestar un cambio por la ruta.
  Future<void>? demoraDeLista;

  /// Como el servidor: nulo si se aceptó.
  String? aplicarALaLista(String id, CambioDeLista cambio) {
    if (_aplicados.contains(id)) return null;
    if (cambio.viajeId != null && cambio.viajeId != viajeId) {
      if (yaEntraron.contains(cambio.cosa)) return 'ya_entro';
      if (cambio.marca?.estado == EstadoEnLista.comprado) {
        return 'viaje_cerrado';
      }
    }
    viajeId ??= 'v1';
    _aplicados.add(id);
    final antes = delViaje[cambio.cosa] ?? LineaDelViaje(cambio.cosa);
    if (cambio.marca case final marca?
        when antes.marcaEn?.isAfter(cambio.en) ?? false) {
      final comprado = marca.estado == EstadoEnLista.comprado;
      final rechazo = comprado && !antes.comprada
          ? 'cambio_mas_nuevo'
          : comprado &&
                marca.precio != null &&
                marca.precio != antes.marca!.precio
          ? 'otro_precio_mas_nuevo'
          : null;
      if (rechazo != null) _aplicados.remove(id);
      return rechazo;
    }
    final linea = delViaje[cambio.cosa] = antes.con(cambio);
    anotados = [
      for (final e in anotados)
        e.conLineas([
          for (final l in e.lineas)
            cosaDeEncargo(e.id, l.id) == cambio.cosa &&
                    {
                      EstadoDeLinea.pendiente,
                      EstadoDeLinea.comprado,
                    }.contains(l.estado)
                ? l.enEstado(
                    linea.comprada
                        ? EstadoDeLinea.comprado
                        : EstadoDeLinea.pendiente,
                  )
                : l,
        ]),
    ];
    return null;
  }

  @override
  Future<DatosDeLista> listaDeCompras(Usuario usuario) async {
    pedidosDeLista.add(usuario);
    _revisar(usuario);
    return DatosDeLista(
      viajeId: viajeId,
      lineas: {...delViaje},
      proveedores: DatosDeCompras(susProveedores, deProductos),
      existencias: {for (final e in loQueHay) e.productoId: e.cantidad},
      minimos: {...minimos},
      codigos: conCodigos ? codigos : const {},
      confirmados: conCodigos ? confirmados : const [],
      dinero: dineroDe(viajeId),
    );
  }

  @override
  Future<LineaDelViaje> cambiarLista(
    Usuario usuario,
    String id,
    CambioDeLista cambio,
  ) async {
    _revisar(usuario);
    await demoraDeLista;
    _revisar(usuario);
    porLaRuta.add(cambio);
    if (aplicarALaLista(id, cambio) case final codigo?) throw Rechazo(codigo);
    return delViaje[cambio.cosa]!;
  }

  @override
  Future<void> ponerMinimo(
    Usuario usuario,
    String productoId,
    Decimal? minimo,
  ) async {
    if (!conectada) throw const SinConexion();
    minimo == null ? minimos.remove(productoId) : minimos[productoId] = minimo;
  }

  void _revisar(Usuario usuario) {
    if (!conectada) throw const SinConexion();
    if (!usuario.esDueno) throw const Rechazo('solo_dueno');
    if (!encendidas.contains(Funcion.compras)) {
      throw const Rechazo('funcion_apagada');
    }
  }
}
