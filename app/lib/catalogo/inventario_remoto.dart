import '../api/api_pos.dart';
import '../dominio/medidas.dart';
import 'producto.dart';

/// Una línea de Entrada como la arma la pantalla: la Cantidad real en la unidad en que llegó y su Costo por esa unidad.
class LineaDeEntrada {
  LineaDeEntrada({required this.producto, required this.unidad, required this.equivalencia, this.cantidad, this.costo});

  final Producto producto;
  Unidad unidad;

  /// Unidades base por unidad; el Dueño la corrige si la caja trajo 41.3 kg.
  double equivalencia;
  double? cantidad;
  double? costo;

  Map<String, Object?> aJson() => {
        'productoId': producto.id,
        'unidad': unidad.codigo,
        'equivalencia': equivalencia,
        'cantidad': cantidad,
        'costo': costo,
      };
}

/// Un movimiento del historial de un Producto.
class MovimientoDeInventario {
  const MovimientoDeInventario({
    required this.tipo,
    required this.cantidad,
    required this.existenciasDespues,
    required this.usuarioNombre,
    required this.fechaHora,
    this.costo,
    this.deQuien,
    this.nota,
    this.motivo,
  });

  factory MovimientoDeInventario.deJson(Map<String, Object?> j) => MovimientoDeInventario(
        tipo: j['tipo'] as String,
        cantidad: Cantidad.deNumero(j['cantidad'] as num),
        existenciasDespues: Cantidad.deNumero(j['existenciasDespues'] as num),
        usuarioNombre: j['usuarioNombre'] as String? ?? '',
        fechaHora: DateTime.parse(j['fechaHora'] as String),
        costo: (j['costo'] as num?)?.toDouble(),
        deQuien: j['deQuien'] as String?,
        nota: j['nota'] as String?,
        motivo: j['motivo'] as String?,
      );

  /// "venta", "entrada", "ajuste", "anulacion", "devolucion"…
  final String tipo;
  final Cantidad cantidad;
  final Cantidad existenciasDespues;
  final String usuarioNombre;
  final DateTime fechaHora;
  final double? costo;
  final String? deQuien;
  final String? nota;

  /// El motivo de un Ajuste.
  final String? motivo;
}

/// Los motivos fijos de un Ajuste. "otro" pide nota.
enum MotivoAjuste { conteo, merma, dano, robo, consumo, devolucionProveedor, otro }

/// Un Producto en o bajo su Mínimo, o con Existencias negativas.
class ProductoBajo {
  const ProductoBajo({required this.id, required this.nombre, required this.unidad, required this.existencias, this.minimo});

  factory ProductoBajo.deJson(Map<String, Object?> j) => ProductoBajo(
        id: j['id'] as String,
        nombre: j['nombre'] as String,
        unidad: j['unidad'] as String,
        existencias: (j['existencias'] as num).toDouble(),
        minimo: (j['minimo'] as num?)?.toDouble(),
      );

  final String id;
  final String nombre;
  final String unidad;
  final double existencias;
  final double? minimo;
}

/// Entradas e historial. Todo pide conexión: lanza [SinConexion] sin internet.
class InventarioRemoto {
  const InventarioRemoto(this.api);

  final ApiPos api;

  Future<void> registrarEntrada({String? deQuien, String? nota, required List<LineaDeEntrada> lineas}) =>
      api.post('/entradas', {'deQuien': deQuien, 'nota': nota, 'lineas': [for (final l in lineas) l.aJson()]});

  /// Ajuste con motivo fijo. El Conteo físico manda lo [contado]; los demás, cuánto cambia ([cantidad], con signo).
  Future<void> ajustar(String productoId, MotivoAjuste motivo, {double? cantidad, double? contado, String? nota}) =>
      api.post('/productos/$productoId/ajustes', {
        'motivo': motivo.name,
        'cantidad': ?cantidad,
        'contado': ?contado,
        'nota': ?nota,
      });

  /// Mínimo opcional; null lo quita.
  Future<void> ponerMinimo(String productoId, double? minimo) => api.put('/productos/$productoId/minimo', {'minimo': minimo});

  Future<List<ProductoBajo>> existenciasBajas() async => [
        for (final p in await api.get('/productos/existencias-bajas') as List<Object?>) ProductoBajo.deJson(p as Map<String, Object?>),
      ];

  Future<List<MovimientoDeInventario>> historial(String productoId) async => [
        for (final m in await api.get('/productos/$productoId/historial') as List<Object?>)
          MovimientoDeInventario.deJson(m as Map<String, Object?>),
      ];
}
