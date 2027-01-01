import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'errores.dart';
import 'fiado.dart';
import 'turno.dart';

/// Solo el Dueño. Pide conexión.
class PantallaConfiguracion extends StatefulWidget {
  const PantallaConfiguracion({super.key, required this.caja});

  final Caja caja;

  @override
  State<PantallaConfiguracion> createState() => _PantallaConfiguracionState();
}

class _PantallaConfiguracionState extends State<PantallaConfiguracion> {
  late Future<List<EstadoFuncion>> _estados = widget.caja.funciones();
  bool _guardando = false;

  void _cargar() => setState(() {
    _estados = widget.caja.funciones()..ignore(); // lo muestra Cargado
  });

  Future<void> _cambiar(Funcion funcion, bool encendida) async {
    setState(() => _guardando = true);
    try {
      final estados = await widget.caja.cambiarFuncion(funcion, encendida);
      if (!mounted) return;
      setState(() {
        _estados = SynchronousFuture(estados);
      });
    } on Exception catch (error) {
      if (!mounted) return;
      avisarError(context, error);
      _cargar(); // quizá sí se guardó y solo se perdió la respuesta
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(textos.configuracion, style: estilos.headlineSmall),
                      const SizedBox(height: 6),
                      Text(
                        textos.configuracionAyuda,
                        style: estilos.bodyMedium,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        textos.funcionesOpcionales,
                        style: estilos.titleMedium,
                      ),
                    ],
                  ),
                ),
                Cargado(
                  futuro: _estados,
                  reintentar: _cargar,
                  construir: (estados) => Column(
                    children: [
                      for (final estado in estados) ...[
                        _fila(textos, estado),
                        const Divider(),
                      ],
                    ],
                  ),
                ),
                if (widget.caja.encendida(Funcion.encargos))
                  _Porcentaje(caja: widget.caja),
                if (widget.caja.encendida(Funcion.encargos))
                  ReglaDelLimite(caja: widget.caja),
                EsteDispositivo(caja: widget.caja),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fila(Textos textos, EstadoFuncion estado) {
    final colores = Theme.of(context).colorScheme;
    final estilos = Theme.of(context).textTheme;
    final sinCompras =
        estado.funcion == Funcion.codigosDelProveedor &&
        !widget.caja.encendida(Funcion.compras);
    final (nombre, ayuda) = switch (estado.funcion) {
      Funcion.encargos => (textos.encargos, textos.encargosAyuda),
      Funcion.compras => (textos.compras, textos.comprasAyuda),
      Funcion.codigosDelProveedor => (
        textos.codigosDelProveedor,
        sinCompras ? textos.necesitaCompras : textos.codigosDelProveedorAyuda,
      ),
    };
    final fijo = _guardando || sinCompras || estado.motivo != null;
    return MergeSemantics(
      key: ValueKey('funcion-${estado.funcion.name}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(nombre, style: estilos.titleSmall),
                  Text(ayuda, style: estilos.bodyMedium),
                  if (estado.motivo case final motivo?)
                    Text(
                      textoDeMotivo(textos, motivo),
                      style: estilos.bodyMedium?.copyWith(
                        color: colores.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            Switch(
              value: estado.encendida,
              activeTrackColor: colores.tertiary,
              onChanged: fijo ? null : (v) => _cambiar(estado.funcion, v),
            ),
          ],
        ),
      ),
    );
  }
}

/// Con cuánto se sugiere el precio de un Encargo a partir de su costo.
class _Porcentaje extends StatefulWidget {
  const _Porcentaje({required this.caja});

  final Caja caja;

  @override
  State<_Porcentaje> createState() => _PorcentajeState();
}

class _PorcentajeState extends State<_Porcentaje> {
  late final _escrito = TextEditingController(
    text: widget.caja.encargos.porcentaje?.toString(),
  );
  bool _guardando = false;

  @override
  void dispose() {
    _escrito.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await widget.caja.encargos.cambiarPorcentaje(
        leerNumero(_escrito.text, cero: true)!,
      );
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final porcentaje = leerNumero(_escrito.text, cero: true);
    final bien = porcentaje != null && porcentaje.toDouble() <= 1000;
    final cambio = porcentaje != widget.caja.encargos.porcentaje;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(textos.precios, style: estilos.titleMedium),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('porcentaje'),
                  controller: _escrito,
                  enabled: !_guardando,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: textos.porcentajeParaSugerir,
                    helperText: textos.porcentajeAyuda,
                    errorText: bien ? null : textos.porcentajeInvalido,
                  ),
                ),
              ),
              FilledButton(
                onPressed: bien && cambio && !_guardando ? _guardar : null,
                child: Text(textos.guardar),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
