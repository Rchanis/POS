import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../aplicacion.dart';
import '../caja/diseno_caja.dart';
import '../catalogo/catalogo_remoto.dart';
import '../dominio/dinero.dart';
import '../dominio/precio.dart';
import '../guia/guia_de_inicio.dart';
import '../l10n/textos.dart';
import 'datos_fiscales.dart';
import 'productos.dart';
import 'usuarios.dart';

/// El Diseño de caja que se sugiere: Botones con foto en celular y tablet, Lista con buscador en la compu.
TipoDiseno disenoSugerido(TargetPlatform plataforma) => switch (plataforma) {
      TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => TipoDiseno.botones,
      _ => TipoDiseno.lista,
    };

/// La Guía de inicio del Dueño: un paso obligatorio a la vez, en orden. Si se interrumpe, retoma donde quedó.
class PantallaGuia extends StatefulWidget {
  const PantallaGuia({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  @override
  State<PantallaGuia> createState() => _PantallaGuiaState();
}

class _PantallaGuiaState extends State<PantallaGuia> {
  final _nombre = TextEditingController();
  final _pin = TextEditingController();
  final _fondo = TextEditingController(text: '0');
  Regimen _regimen = Regimen.general;
  TipoDiseno? _diseno;
  bool _ocupado = false;
  String? _error;

  Aplicacion get _app => widget.aplicacion;
  GuiaRemota get _guia => GuiaRemota(_app.api);

  @override
  void initState() {
    super.initState();
    _nombre.text = _app.nombreNegocio ?? '';
  }

  Future<void> _paso(Future<void> Function() accion) async {
    final t = Textos.of(context);
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await accion();
      await _app.recargarGuia();
    } catch (e) {
      if (mounted) setState(() => _error = mensajeDeError(t, e));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _confirmarNegocio() async {
    final t = Textos.of(context);
    if (_nombre.text.trim().isEmpty) return setState(() => _error = t.faltaNombre);
    await _paso(() async {
      await _guia.confirmarNegocio(_nombre.text, _regimen);
      await _app.recargarNegocio();
    });
  }

  Future<void> _ponerPin() async {
    final t = Textos.of(context);
    if (!RegExp(r'^\d{4}$').hasMatch(_pin.text)) return setState(() => _error = t.pinDeCuatroDigitos);
    await _paso(() => _guia.ponerPin(_pin.text));
  }

  Future<void> _registrar(String tipo, TipoDiseno diseno) => _paso(() async {
        await _app.registrarDispositivo(tipo);
        final caja = _app.dispositivo;
        if (tipo == 'Caja' && caja != null) {
          await CatalogoRemoto(_app.api).guardarDiseno(caja.id, DisenoCaja(tipo: diseno));
          await _app.motor?.sincronizar();
        }
      });

  Future<void> _abrirTurno() async {
    final t = Textos.of(context);
    final fondo = Dinero.leer(_fondo.text.trim().isEmpty ? '0' : _fondo.text);
    if (fondo == null) return setState(() => _error = t.montoInvalido);
    final motor = _app.motor;
    if (motor == null) return;
    await _paso(() async {
      await motor.abrirTurno(fondo);
      await motor.sincronizar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final paso = _app.guia?.pasoActual;
    final pasos = _app.guia?.pendientes ?? const <String>[];
    final tema = Theme.of(context).textTheme;
    final contenido = switch (paso) {
      'negocio' => [
          Text(t.guiaNegocioTitulo, style: tema.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _nombre, decoration: InputDecoration(labelText: t.nombreDelNegocio)),
          const SizedBox(height: 16),
          Text(t.regimen, style: tema.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<Regimen>(
            segments: [
              ButtonSegment(value: Regimen.general, label: Text(t.regimenGeneral)),
              ButtonSegment(value: Regimen.pequenoContribuyente, label: Text(t.regimenPequeno)),
            ],
            selected: {_regimen},
            onSelectionChanged: (s) => setState(() => _regimen = s.single),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _ocupado ? null : _confirmarNegocio, child: Text(t.siguiente)),
        ],
      'avisoFel' => [
          Text(t.avisoFelTitulo, style: tema.titleLarge),
          const SizedBox(height: 16),
          Text(t.avisoFelTexto),
          const SizedBox(height: 24),
          FilledButton(onPressed: _ocupado ? null : () => _paso(_guia.confirmarAvisoFel), child: Text(t.avisoFelEntendido)),
        ],
      'pin' => [
          Text(t.guiaPinTitulo, style: tema.titleLarge),
          const SizedBox(height: 8),
          Text(t.guiaPinTexto),
          const SizedBox(height: 16),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 4,
            decoration: InputDecoration(labelText: t.pin),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _ocupado ? null : _ponerPin, child: Text(t.siguiente)),
        ],
      'dispositivo' => _pasoDispositivo(t, tema),
      'primerTurno' => [
          Text(t.fondoInicialTitulo, style: tema.titleLarge),
          const SizedBox(height: 8),
          Text(t.fondoInicialPregunta),
          const SizedBox(height: 16),
          TextField(
            controller: _fondo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t.fondoInicial, prefixText: 'Q'),
          ),
          const SizedBox(height: 16),
          if (_app.motor == null) Text(t.guiaTurnoEnLaCaja),
          FilledButton(onPressed: _ocupado || _app.motor == null ? null : _abrirTurno, child: Text(t.abrirTurno)),
        ],
      _ => [const Center(child: CircularProgressIndicator())],
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(t.guiaDeInicio),
        actions: [TextButton(onPressed: _app.cerrarSesion, child: Text(t.salir))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            if (paso != null)
              Text(t.guiaPasoDe(PasosDeLaGuia.numero(paso), PasosDeLaGuia.total), style: tema.labelLarge),
            if (pasos.isNotEmpty) const SizedBox(height: 8),
            ...contenido,
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ]),
        ),
      ),
    );
  }

  List<Widget> _pasoDispositivo(Textos t, TextTheme tema) {
    final diseno = _diseno ?? disenoSugerido(defaultTargetPlatform);
    return [
      Text(t.registrarDispositivoTitulo, style: tema.titleLarge),
      const SizedBox(height: 16),
      Text(t.disenoSugerido, style: tema.titleSmall),
      const SizedBox(height: 8),
      SegmentedButton<TipoDiseno>(
        segments: [
          ButtonSegment(value: TipoDiseno.botones, label: Text(t.disenoBotones)),
          ButtonSegment(value: TipoDiseno.lista, label: Text(t.disenoLista)),
        ],
        selected: {diseno},
        onSelectionChanged: (s) => setState(() => _diseno = s.single),
      ),
      const SizedBox(height: 24),
      FilledButton(onPressed: _ocupado ? null : () => _registrar('Caja', diseno), child: Text(t.registrarComoCaja)),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _ocupado ? null : () => _registrar('SoloAdministrar', diseno),
        child: Text(t.registrarSoloAdministrar),
      ),
    ];
  }
}

/// Los pasos obligatorios de la guía, en orden.
abstract final class PasosDeLaGuia {
  static const pasos = ['negocio', 'avisoFel', 'pin', 'dispositivo', 'primerTurno'];
  static int get total => pasos.length;
  static int numero(String paso) => pasos.indexOf(paso) + 1;
}

/// Primeros pasos en Inicio: lo que el Dueño saltó, que se marca solo al completarse y se puede ocultar.
class TarjetaPrimerosPasos extends StatelessWidget {
  const TarjetaPrimerosPasos({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  String _titulo(Textos t, String paso) => switch (paso) {
        'registrarCaja' => t.pasoRegistrarCaja,
        'productos' => t.pasoProductos,
        'nit' => t.pasoNit,
        'logo' => t.pasoLogo,
        'impresora' => t.pasoImpresora,
        'cajeros' => t.pasoCajeros,
        _ => paso,
      };

  Future<void> _abrir(BuildContext context, String paso) async {
    final api = aplicacion.api;
    final Widget? pantalla = switch (paso) {
      'productos' => PantallaProductos(catalogo: CatalogoRemoto(api)),
      'nit' || 'logo' => PantallaDatosFiscales(api: api),
      'cajeros' => PantallaUsuarios(api: api),
      _ => null,
    };
    if (paso == 'impresora') {
      await GuiaRemota(api).marcarPaso('impresora');
    } else if (pantalla != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => pantalla));
    }
    await aplicacion.recargarGuia();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final guia = aplicacion.guia;
    if (guia == null || !guia.mostrarPrimerosPasos) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            title: Text(t.primerosPasos, style: Theme.of(context).textTheme.titleMedium),
            trailing: TextButton(
              onPressed: () async {
                await GuiaRemota(aplicacion.api).ocultarPrimerosPasos();
                await aplicacion.recargarGuia();
              },
              child: Text(t.ocultar),
            ),
          ),
          for (final p in guia.primerosPasos)
            ListTile(
              leading: Icon(p.hecho ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: p.hecho ? Theme.of(context).colorScheme.primary : null),
              title: Text(_titulo(t, p.paso)),
              subtitle: p.paso == 'registrarCaja' ? Text(t.pasoRegistrarCajaAyuda) : null,
              onTap: p.hecho || p.paso == 'registrarCaja' ? null : () => _abrir(context, p.paso),
            ),
        ]),
      ),
    );
  }
}
