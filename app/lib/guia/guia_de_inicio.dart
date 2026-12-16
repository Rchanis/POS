import '../api/api_pos.dart';
import '../dominio/precio.dart';

/// Un paso de Primeros pasos: lo que el Dueño saltó con "Después". Se marca solo al completarse.
class PasoInicial {
  const PasoInicial(this.paso, this.hecho);

  /// registrarCaja, productos, nit, logo, impresora o cajeros.
  final String paso;
  final bool hecho;
}

/// Dónde va la Guía de inicio del Dueño: los pasos obligatorios que faltan, en orden, y Primeros pasos.
class EstadoGuia {
  const EstadoGuia({required this.pendientes, required this.primerosPasos, required this.primerosPasosOcultos});

  factory EstadoGuia.deJson(Map<String, Object?> j) => EstadoGuia(
        pendientes: [for (final p in j['pendientes'] as List<Object?>) p as String],
        primerosPasos: [
          for (final p in (j['primerosPasos'] as List<Object?>).cast<Map<String, Object?>>())
            PasoInicial(p['paso'] as String, p['hecho'] as bool),
        ],
        primerosPasosOcultos: j['primerosPasosOcultos'] as bool,
      );

  /// negocio, avisoFel, pin, dispositivo y primerTurno, los que falten. Vacío: la guía terminó.
  final List<String> pendientes;
  final List<PasoInicial> primerosPasos;
  final bool primerosPasosOcultos;

  bool get terminada => pendientes.isEmpty;

  /// El paso donde la guía retoma.
  String? get pasoActual => pendientes.isEmpty ? null : pendientes.first;

  /// Primeros pasos se ve en Inicio mientras quede alguno y el Dueño no lo haya ocultado.
  bool get mostrarPrimerosPasos => terminada && !primerosPasosOcultos && primerosPasos.any((p) => !p.hecho);
}

/// La Guía de inicio en la API. Todo pide conexión: la guía se sigue en línea.
class GuiaRemota {
  const GuiaRemota(this.api);

  final ApiPos api;

  Future<EstadoGuia> estado() async => EstadoGuia.deJson(await api.get('/guia') as Map<String, Object?>);

  Future<void> confirmarNegocio(String nombre, Regimen regimen) =>
      api.put('/guia/negocio', {'nombre': nombre.trim(), 'regimen': regimen.codigo});

  /// "Este sistema no emite facturas": la confirmación queda guardada con quién y cuándo.
  Future<void> confirmarAvisoFel() => api.post('/guia/aviso-fel', const <String, Object?>{});

  Future<void> ponerPin(String pin) => api.put('/usuarios/yo/pin', {'pin': pin});

  /// Para los pasos que no se pueden deducir (la impresora).
  Future<void> marcarPaso(String paso) => api.post('/guia/pasos/$paso', const <String, Object?>{});

  Future<void> ocultarPrimerosPasos() => api.put('/guia/primeros-pasos', {'ocultos': true});
}
