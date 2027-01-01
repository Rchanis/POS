import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/viaje.dart';
import '../formato.dart';
import '../tema.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'lista_de_compras.dart';
import 'piezas.dart';

/// Recibir el Viaje completo: se ve qué va a entrar y se confirma con un toque. Pide conexión.
class LlegoViaje extends StatefulWidget {
  const LlegoViaje({super.key, required this.caja, required this.alLlegar});

  final Caja caja;
  final VoidCallback alLlegar;

  @override
  State<LlegoViaje> createState() => _LlegoViajeState();
}

class _LlegoViajeState extends State<LlegoViaje> {
  late Future<ViajePorLlegar> _viaje = _pedir();
  bool _guardando = false;

  /// Por qué falló el último intento; sigue a la vista junto a lo que hay ahora.
  Object? _error;

  Future<ViajePorLlegar> _pedir() =>
      widget.caja.viaje.porLlegar()..ignore(); // lo muestra Cargado

  void _cargar() => setState(() {
    _viaje = _pedir();
  });

  Future<void> _llego(ViajePorLlegar viaje) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    final textos = Textos.of(context);
    final avisos = ScaffoldMessenger.of(context);
    try {
      await widget.caja.viaje.llego(viaje);
      avisos.showSnackBar(
        SnackBar(
          content: Text(
            widget.caja.encendida(Funcion.encargos)
                ? textos.llegoTodo
                : textos.llegoTodoSinEncargos,
          ),
        ),
      );
      if (mounted) widget.alLlegar();
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = error;
      });
      // Sin respuesta se queda lo que se vio: repetirlo con lo mismo no hace nada dos veces.
      if (error is Rechazo) _cargar();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_error case final error?)
        Franja(textoDeError(Textos.of(context), error), falla: true),
      Expanded(
        child: Cargado(
          futuro: _viaje,
          reintentar: _cargar,
          construir: (viaje) => viaje.cosas.isEmpty
              ? _nada(Textos.of(context))
              : PantallaConPanel(
                  contenido: ListView(
                    children: [
                      _confirmar(Textos.of(context), viaje),
                      if (!esComputadora(context))
                        ..._loQueLlega(Textos.of(context), viaje),
                    ],
                  ),
                  panel: ListView(
                    children: _loQueLlega(Textos.of(context), viaje),
                  ),
                ),
        ),
      ),
    ],
  );

  Widget _nada(Textos textos) => ListView(
    padding: const EdgeInsets.all(14),
    children: [
      Text(
        textos.nadaEnCamino,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(textos.nadaEnCaminoAyuda),
    ],
  );

  Widget _confirmar(Textos textos, ViajePorLlegar viaje) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              textos.yaLlego,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              widget.caja.encendida(Funcion.encargos)
                  ? textos.llegoAyuda
                  : textos.llegoAyudaSinEncargos,
            ),
          ],
        ),
      ),
      if (viaje.sinPrecio > 0)
        Franja(
          '${textos.faltanPrecios(viaje.sinPrecio)} ${textos.puedeSeguirSinPrecio}',
        ),
      Padding(
        padding: const EdgeInsets.all(14),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.tertiary,
            minimumSize: const Size.fromHeight(56),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: _guardando ? null : () => _llego(viaje),
          child: Text(textos.llego),
        ),
      ),
    ],
  );

  List<Widget> _loQueLlega(Textos textos, ViajePorLlegar viaje) => [
    for (final (destino, nombre) in [
      (Destino.apartado, textos.apartadoParaClientes),
      (Destino.existencias, textos.entraAExistencias),
      (Destino.yaEstaba, textos.yaEstabaEnLaTienda),
    ])
      if ([
            for (final c in viaje.cosas)
              if (c.destino == destino) c,
          ]
          case final suyas when suyas.isNotEmpty) ...[
        EncabezadoDeGrupo(nombre),
        for (final c in suyas)
          Fila(
            titulo: '${cantidad(c.cantidad)} × ${c.nombre}',
            detalle: _detalle(textos, c),
            derecha: Text(switch (c.costo) {
              final costo? => textos.precioCadaUno(quetzales(costo)),
              null => textos.sinPrecio,
            }, style: Theme.of(context).textTheme.bodyMedium),
          ),
      ],
  ];

  String _detalle(Textos textos, CosaPorLlegar cosa) => switch (cosa.destino) {
    Destino.apartado => switch (widget.caja.encargos.lista
        .where((e) => e.id == cosa.encargoId)
        .firstOrNull) {
      final encargo? => nombreDelCliente(widget.caja, encargo),
      null => '',
    },
    Destino.existencias =>
      cosa.quedaPorCompletar ? textos.productoPorCompletar : '',
    Destino.yaEstaba => textos.noEntraOtraVez,
  };
}
