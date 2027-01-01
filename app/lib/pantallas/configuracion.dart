import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../textos/textos.dart';
import 'errores.dart';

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
