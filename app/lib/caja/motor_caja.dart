import 'package:uuid/uuid.dart';

import '../api/api_pos.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../dominio/precio.dart';
import '../local/base_local.dart';
import 'texto.dart';
import 'turno.dart';
import 'venta.dart';

export 'turno.dart';

/// El Usuario que está usando la Caja.
class UsuarioCaja {
  const UsuarioCaja({required this.id, required this.nombre, required this.rol});

  factory UsuarioCaja.deJson(Map<String, Object?> j) =>
      UsuarioCaja(id: j['id'] as String, nombre: j['nombre'] as String, rol: j['rol'] as String);

  final String id;
  final String nombre;
  final String rol;

  bool get esDueno => rol == 'Dueno';

  Map<String, Object?> aJson() => {'id': id, 'nombre': nombre, 'rol': rol};
}

/// Los datos fiscales del Negocio que salen en el Ticket.
class DatosFiscales {
  const DatosFiscales({
    this.nit,
    this.razonSocial,
    this.nombreComercial,
    this.establecimiento,
    this.direccion,
    this.fraseIsr,
    this.logo,
  });

  factory DatosFiscales.deJson(Map<String, Object?> j) => DatosFiscales(
        nit: j['nit'] as String?,
        razonSocial: j['razonSocial'] as String?,
        nombreComercial: j['nombreComercial'] as String?,
        establecimiento: j['establecimiento'] as String?,
        direccion: j['direccion'] as String?,
        fraseIsr: j['fraseIsr'] as String?,
        logo: j['logo'] as String?,
      );

  final String? nit;
  final String? razonSocial;
  final String? nombreComercial;
  final String? establecimiento;
  final String? direccion;
  final String? fraseIsr;

  /// PNG en base64.
  final String? logo;

  Map<String, Object?> aJson() => {
        'nit': nit,
        'razonSocial': razonSocial,
        'nombreComercial': nombreComercial,
        'establecimiento': establecimiento,
        'direccion': direccion,
        'fraseIsr': fraseIsr,
        'logo': logo,
      };
}

/// La configuración que la Caja bajó del servidor.
class ConfiguracionCaja {
  const ConfiguracionCaja({
    required this.nombreNegocio,
    required this.nombreCaja,
    required this.serie,
    required this.regimen,
    this.datosFiscales,
  });

  factory ConfiguracionCaja.deJson(Map<String, Object?> j) => ConfiguracionCaja(
        nombreNegocio: j['nombreNegocio'] as String,
        nombreCaja: j['nombreCaja'] as String,
        serie: j['serie'] as String,
        regimen: Regimen.deCodigo(j['regimen'] as String),
        datosFiscales: j['datosFiscales'] == null ? null : DatosFiscales.deJson(j['datosFiscales'] as Map<String, Object?>),
      );

  final DatosFiscales? datosFiscales;

  final String nombreNegocio;
  final String nombreCaja;

  /// Serie de Tickets de la Caja ("C1").
  final String serie;

  /// Régimen del Negocio; cada Venta guarda una copia.
  final Regimen regimen;

  Map<String, Object?> aJson() => {
        'nombreNegocio': nombreNegocio,
        'nombreCaja': nombreCaja,
        'serie': serie,
        'regimen': regimen.codigo,
        'datosFiscales': datosFiscales?.aJson(),
      };
}

/// Cómo terminó un intento de sincronizar.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({required this.conectado});

  final bool conectado;
}

/// El motor de la Caja: todo lo que pasa en el dispositivo, debajo de la pantalla.
///
/// Funciona igual con y sin conexión para lo permitido sin internet. La base local es la copia del catálogo y la
/// configuración, y la cola de lo hecho en la Caja.
class MotorCaja {
  MotorCaja({
    required this.api,
    required this.base,
    required this.dispositivo,
    required this.usuario,
    DateTime Function()? ahora,
  }) : _ahora = ahora ?? DateTime.now;

  final ApiPos api;
  final BaseLocal base;
  final DispositivoApi dispositivo;
  final DateTime Function() _ahora;

  /// Quién está usando la Caja ahora.
  UsuarioCaja usuario;

  /// La Venta que se está armando. Vive en memoria hasta que se cobra.
  final ventaEnCurso = VentaEnCurso();

  static const _productos = 'productos';
  static const _caja = 'caja';
  static const _ventas = 'ventas';
  static const _cola = 'cola';
  static const _movimientos = 'movimientos';
  static const _cortes = 'cortes';
  static const _uuid = Uuid();

  /// Las operaciones que cambian la base se hacen de a una, para que la numeración no se cruce.
  Future<void> _ultima = Future.value();

  Future<T> _enOrden<T>(Future<T> Function() accion) {
    final resultado = _ultima.then((_) => accion());
    _ultima = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  /// Sube la cola y baja los cambios del servidor. Sin conexión no falla: devuelve `conectado: false`.
  Future<ResultadoSincronizacion> sincronizar() async {
    try {
      await _subir();
      await _bajar();
      await _anotarSincronizacion();
      return const ResultadoSincronizacion(conectado: true);
    } on SinConexion {
      return const ResultadoSincronizacion(conectado: false);
    }
  }

  /// Aviso a partir de cuántas horas sin sincronizar (parámetro).
  static const avisoSinSincronizarDespues = Duration(hours: 24);

  /// Cuántas Ventas faltan por subir, si la Caja lleva [despues] sin sincronizar y tiene algo pendiente; si no, null.
  Future<int?> avisoSinSincronizar({Duration despues = avisoSinSincronizarDespues}) async {
    final ventas = (await base.todos(_cola)).where((o) => o['tipo'] == 'venta').length;
    if (ventas == 0) return null;
    final ultima = await _ultimaSincronizacion();
    if (ultima != null && _ahora().difference(ultima) < despues) return null;
    return ventas;
  }

  Future<DateTime?> _ultimaSincronizacion() async {
    final json = await base.leer(_caja, 'ultimaSincronizacion');
    return json == null ? null : DateTime.parse(json['en'] as String);
  }

  Future<void> _anotarSincronizacion() =>
      base.guardar(_caja, 'ultimaSincronizacion', {'en': _ahora().toUtc().toIso8601String()});

  /// Cuántas operaciones esperan subir.
  Future<int> pendientesDeSubir() async => (await base.todos(_cola)).length;

  /// Espera a que termine la subida en segundo plano que dispararon las últimas operaciones.
  Future<void> esperarSubida() async {
    while (_subiendo != null) {
      await _subiendo;
    }
  }

  Future<void>? _subiendo;

  /// Después de encolar algo, lo sube sin esperar. Sin conexión queda en la cola para la siguiente vez.
  void _subirEnSegundoPlano() {
    if (_subiendo != null) {
      _otraVuelta = true;
      return;
    }
    _subiendo = () async {
      do {
        _otraVuelta = false;
        try {
          await _subir();
        } on SinConexion {
          break;
        } on ErrorApi {
          break;
        }
      } while (_otraVuelta);
    }()
        .whenComplete(() => _subiendo = null);
  }

  bool _otraVuelta = false;
  static const _tamanoDeLote = 50;

  /// Sube la cola en lotes, en orden. Lo aceptado sale de la cola; lo rechazado se aparta con su motivo.
  Future<void> _subir() async {
    while (true) {
      final lote = (await base.todos(_cola)).take(_tamanoDeLote).toList();
      if (lote.isEmpty) return;
      final respuesta = await api.postCaja('/subida', {'operaciones': lote}) as Map<String, Object?>;
      final aceptadas = (respuesta['aceptadas'] as List<Object?>).cast<String>();
      final rechazadas = (respuesta['rechazadas'] as List<Object?>? ?? const []).cast<Map<String, Object?>>();
      await base.escribir([
        for (final id in aceptadas) Borrar(_cola, id),
        for (final r in rechazadas) ...[
          Borrar(_cola, r['id'] as String),
          Guardar('rechazadas', r['id'] as String, {
            'operacion': lote.firstWhere((o) => o['id'] == r['id'], orElse: () => const {}),
            'motivo': r['motivo'],
          }),
        ],
      ]);
      await _anotarSincronizacion();
      if (aceptadas.isEmpty && rechazadas.isEmpty) return;
    }
  }

  Future<void> _bajar() async {
    final marca = (await base.leer(_caja, 'marca'))?['marca'] as int? ?? 0;
    final bajada = await api.getCaja('/bajada?marca=$marca') as Map<String, Object?>;
    final negocio = bajada['negocio'] as Map<String, Object?>;
    final disp = bajada['dispositivo'] as Map<String, Object?>;
    await base.escribir([
      for (final p in (bajada['productos'] as List<Object?>).cast<Map<String, Object?>>())
        Guardar(_productos, p['id'] as String, p),
      Guardar(_caja, 'configuracion', ConfiguracionCaja(
        nombreNegocio: negocio['nombre'] as String,
        nombreCaja: disp['nombre'] as String,
        serie: disp['serie'] as String? ?? '',
        regimen: Regimen.deCodigo(negocio['regimen'] as String),
        datosFiscales: negocio['datosFiscales'] == null
            ? null
            : DatosFiscales.deJson(negocio['datosFiscales'] as Map<String, Object?>),
      ).aJson()),
      Guardar(_caja, 'marca', {'marca': bajada['marca']}),
    ]);
  }

  Future<ConfiguracionCaja?> configuracion() async {
    final json = await base.leer(_caja, 'configuracion');
    return json == null ? null : ConfiguracionCaja.deJson(json);
  }

  /// Los Productos que la Caja tiene guardados, en el orden en que se crearon.
  Future<List<Producto>> productos() async => [for (final p in await base.todos(_productos)) Producto.deJson(p)];

  /// Busca por nombre, sin importar mayúsculas ni tildes.
  Future<List<Producto>> buscar(String texto) async {
    final buscado = normalizar(texto.trim());
    return [for (final p in await productos()) if (normalizar(p.nombre).contains(buscado)) p];
  }

  // ---------------------------------------------------------------- Turno

  Future<Turno?> turnoAbierto() async {
    final json = await base.leer(_caja, 'turno');
    return json == null ? null : Turno(json);
  }

  /// Abre el Turno con su Fondo inicial (puede ser Q0). La apertura sube por la cola.
  Future<Turno> abrirTurno(Dinero fondoInicial) => _enOrden(() async {
        if (await turnoAbierto() != null) throw const TurnoYaAbierto();
        final propuesto = await fondoPropuesto();
        final turno = Turno({
          'id': _uuid.v4(),
          'cajaId': dispositivo.id,
          'abiertoEn': _fechaHora(),
          'abiertoPor': usuario.id,
          'fondoInicial': fondoInicial.quetzales,
          'diferenciaFondo': propuesto == null || propuesto == fondoInicial ? null : (fondoInicial - propuesto).quetzales,
        });
        await base.escribir([
          Guardar(_caja, 'turno', turno.aJson()),
          ..._encolar('aperturaTurno', turno.id, turno.aJson()),
        ]);
        _subirEnSegundoPlano();
        return turno;
      });

  /// Lo que se quedó en la Caja en el último corte, para proponerlo como Fondo inicial.
  Future<Dinero?> fondoPropuesto() async {
    final json = await base.leer(_caja, 'fondoPropuesto');
    return json == null ? null : Dinero.deQuetzales(json['monto'] as num);
  }

  /// Entrada o Salida de efectivo de la gaveta, con su motivo, dentro del Turno abierto.
  Future<void> registrarMovimientoEfectivo(TipoMovimiento tipo, Dinero monto, String motivo) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        if (motivo.trim().isEmpty) throw const FaltaMotivo();
        if (monto.esCero || monto.esNegativo) throw const MontoInvalido();
        final id = _uuid.v4();
        final movimiento = {
          'id': id,
          'turnoId': turno.id,
          'tipo': tipo.name,
          'monto': monto.quetzales,
          'motivo': motivo.trim(),
          'fechaHora': _fechaHora(),
          'usuarioId': usuario.id,
        };
        await base.escribir([Guardar(_movimientos, id, movimiento), ..._encolar('movimientoEfectivo', id, movimiento)]);
        _subirEnSegundoPlano();
      });

  /// Corte de caja a ciegas: se escribe solo el total [contado] y cuánto [seQueda] en la gaveta.
  /// Guarda el esperado, la diferencia (que no bloquea) y cierra el Turno.
  Future<Corte> cortar({required Dinero contado, required Dinero seQueda}) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        if (contado.esNegativo || seQueda.esNegativo || seQueda > contado) throw const MontoInvalido();
        final esperado = await _esperadoEnEfectivo(turno);
        final corte = Corte({
          'id': _uuid.v4(),
          'turnoId': turno.id,
          'cajaId': dispositivo.id,
          'fechaHora': _fechaHora(),
          'usuarioId': usuario.id,
          'fondoInicial': turno.fondoInicial.quetzales,
          'esperado': esperado.quetzales,
          'contado': contado.quetzales,
          'diferencia': (contado - esperado).quetzales,
          'seQueda': seQueda.quetzales,
        });
        await base.escribir([
          Guardar(_cortes, corte.id, corte.aJson()),
          Borrar(_caja, 'turno'),
          Guardar(_caja, 'fondoPropuesto', {'monto': seQueda.quetzales}),
          ..._encolar('corteCaja', corte.id, corte.aJson()),
        ]);
        _subirEnSegundoPlano();
        return corte;
      });

  /// Fondo inicial + efectivo de Ventas (neto del vuelto) + Entradas − Salidas. Las Ventas anuladas no cuentan.
  Future<Dinero> _esperadoEnEfectivo(Turno turno) async {
    var esperado = turno.fondoInicial;
    for (final v in await base.todos(_ventas)) {
      if (v['turnoId'] != turno.id || v['estado'] == 'anulada') continue;
      for (final p in Venta(v).pagos) {
        if (p.metodo == Pago.metodoEfectivo) esperado += p.monto;
      }
    }
    for (final m in await base.todos(_movimientos)) {
      if (m['turnoId'] != turno.id) continue;
      final monto = Dinero.deQuetzales(m['monto'] as num);
      esperado = m['tipo'] == TipoMovimiento.entrada.name ? esperado + monto : esperado - monto;
    }
    return esperado;
  }

  // ---------------------------------------------------------------- Venta en curso

  /// Agrega 1 de un Producto por pieza, o suma 1 a su línea si ya está. Pide Turno abierto.
  Future<void> agregar(Producto producto) async {
    if (await turnoAbierto() == null) throw const SinTurnoAbierto();
    final lineas = ventaEnCurso.lineas;
    final existente = lineas.where((l) => l.producto.id == producto.id).firstOrNull;
    if (existente != null) {
      existente.cantidad += Cantidad.entera(1);
    } else {
      lineas.add(LineaEnCurso(producto: producto, cantidad: Cantidad.entera(1)));
    }
  }

  void cambiarCantidad(int indice, Cantidad cantidad) {
    final linea = ventaEnCurso.lineas[indice];
    if (cantidad.esCero || cantidad.esNegativa || !linea.unidad.acepta(cantidad)) throw const CantidadNoPermitida();
    linea.cantidad = cantidad;
  }

  void quitarLinea(int indice) => ventaEnCurso.lineas.removeAt(indice);

  void vaciar() => ventaEnCurso.lineas.clear();

  // ---------------------------------------------------------------- Cobro

  /// Cobra la Venta en curso, le da el siguiente número de la serie de la Caja y la deja en la cola de subida.
  /// El vuelto sale solo del efectivo.
  Future<Venta> cobrar(List<Pago> pagos) => _enOrden(() async {
        final turno = await turnoAbierto();
        if (turno == null) throw const SinTurnoAbierto();
        final lineas = ventaEnCurso.lineas;
        if (lineas.isEmpty) throw const VentaVacia();
        final config = (await configuracion())!;
        final total = ventaEnCurso.total;
        final pagado = pagos.fold(Dinero.cero, (s, p) => s + p.monto);
        if (pagado < total) throw PagoInsuficiente(total - pagado);
        final vuelto = pagado - total;
        final efectivo = pagos.where((p) => p.metodo == Pago.metodoEfectivo).fold(Dinero.cero, (s, p) => s + p.monto);
        if (vuelto > efectivo) throw const PagoInsuficiente(Dinero.cero);

        final siguiente = (await base.leer(_caja, 'serie'))?['siguiente'] as int? ?? 1;
        final lineasJson = [for (final l in lineas) _lineaJson(l, config.regimen)];
        final venta = Venta({
          'id': _uuid.v4(),
          'cajaId': dispositivo.id,
          'serie': config.serie,
          'numero': '${config.serie}-${siguiente.toString().padLeft(4, '0')}',
          'fechaHora': _fechaHora(),
          'moneda': 'GTQ',
          'regimen': config.regimen.codigo,
          'turnoId': turno.id,
          'usuarioId': usuario.id,
          'usuarioNombre': usuario.nombre,
          'receptor': {'tipo': 'CF', 'documento': null, 'nombre': null},
          'lineas': lineasJson,
          'pagos': [for (final p in _aplicarVuelto(pagos, vuelto)) p.aJson()],
          'vuelto': vuelto.quetzales,
          'total': total.quetzales,
          ..._totalesDeImpuesto(lineasJson, config.regimen),
          'estado': 'vigente',
          'marcas': <String>[],
          'fel': {
            for (final campo in ['estado', 'tipo', 'uuid', 'serie', 'numero', 'certificador', 'numeroAcceso', 'xml'])
              campo: null,
          },
        });
        await base.escribir([
          Guardar(_ventas, venta.id, venta.aJson()),
          Guardar(_caja, 'serie', {'siguiente': siguiente + 1}),
          ..._encolar('venta', venta.id, venta.aJson()),
        ]);
        ventaEnCurso.lineas.clear();
        _subirEnSegundoPlano();
        return venta;
      });

  /// Las Ventas del Turno abierto de esta Caja, de la más reciente a la más vieja.
  Future<List<Venta>> ventasDelTurno() async {
    final turno = await turnoAbierto();
    if (turno == null) return const [];
    return [for (final v in await base.todos(_ventas)) if (v['turnoId'] == turno.id) Venta(v)].reversed.toList();
  }

  Map<String, Object?> _lineaJson(LineaEnCurso l, Regimen regimen) {
    final total = l.total;
    final desglose = Precio.desglose(total, regimen);
    return {
      'productoId': l.producto.id,
      'presentacionId': null,
      'descripcion': l.descripcion,
      'cantidad': l.cantidad.valor,
      'unidad': l.unidad.codigo,
      'nota': null,
      'precioLista': l.precio.quetzales,
      'precioCobrado': l.precio.quetzales,
      'descuento': 0.0,
      'total': total.quetzales,
      'gravable': desglose?.gravable.quetzales,
      'iva': desglose?.iva.quetzales,
      'costo': null,
      'autorizadoPor': null,
    };
  }

  /// El gravable y el IVA de la Venta son la suma de los de sus líneas (Régimen General).
  Map<String, Object?> _totalesDeImpuesto(List<Map<String, Object?>> lineas, Regimen regimen) {
    if (regimen == Regimen.pequenoContribuyente) return {'gravable': null, 'iva': null};
    Dinero sumar(String campo) => lineas.fold(Dinero.cero, (s, l) => s + Dinero.deQuetzales(l[campo] as num));
    return {'gravable': sumar('gravable').quetzales, 'iva': sumar('iva').quetzales};
  }

  /// El efectivo queda con el monto aplicado (lo recibido menos el vuelto) y conserva lo recibido.
  List<Pago> _aplicarVuelto(List<Pago> pagos, Dinero vuelto) {
    var restante = vuelto;
    return [
      for (final p in pagos)
        if (p.metodo == Pago.metodoEfectivo && !restante.esCero)
          () {
            final quitar = restante < p.monto ? restante : p.monto;
            restante -= quitar;
            return Pago(metodo: p.metodo, monto: p.monto - quitar, recibido: p.recibido);
          }()
        else
          p,
    ];
  }

  // ---------------------------------------------------------------- Cola de sincronización

  List<Escritura> _encolar(String tipo, String id, Map<String, Object?> datos) => [
        Guardar(_cola, id, {'id': id, 'tipo': tipo, 'datos': datos}),
      ];

  /// Fecha y hora de Guatemala con su desfase: 2026-12-15T09:30:00-06:00.
  String _fechaHora() {
    final local = _ahora().toUtc().subtract(const Duration(hours: 6));
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${dos(local.month)}-${dos(local.day)}T${dos(local.hour)}:${dos(local.minute)}:${dos(local.second)}-06:00';
  }
}
