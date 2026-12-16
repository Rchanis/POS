import 'package:material_ui/material_ui.dart';

import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'compartir_ticket.dart';
import 'turno.dart';
import 'ventas_del_turno.dart';

/// La pantalla de caja: Productos con buscador y la Venta en curso. Funciona sin conexión.
///
/// Toda la lógica está en el [MotorCaja]; esta pantalla solo la muestra.
class PantallaCaja extends StatefulWidget {
  const PantallaCaja({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<PantallaCaja> createState() => _PantallaCajaState();
}

class _PantallaCajaState extends State<PantallaCaja> {
  List<Producto> _productos = const [];
  String _busqueda = '';
  bool _conectado = true;
  int? _pendientesViejas;

  MotorCaja get _motor => widget.motor;

  @override
  void initState() {
    super.initState();
    _cargar();
    _sincronizar();
  }

  Future<void> _sincronizar() async {
    final resultado = await _motor.sincronizar();
    if (!mounted) return;
    setState(() => _conectado = resultado.conectado);
    await _cargar();
  }

  Future<void> _cargar() async {
    final productos = _busqueda.isEmpty ? await _motor.productos() : await _motor.buscar(_busqueda);
    final pendientes = await _motor.avisoSinSincronizar();
    if (mounted) {
      setState(() {
        _productos = productos;
        _pendientesViejas = pendientes;
      });
    }
  }

  /// Agrega el Producto. Si no hay Turno, pide el Fondo inicial, abre el Turno y sigue.
  Future<void> _agregar(Producto producto) async {
    try {
      await _motor.agregar(producto);
    } on SinTurnoAbierto {
      if (!mounted) return;
      final t = Textos.of(context);
      final propuesto = await _motor.fondoPropuesto();
      if (!mounted) return;
      final fondo = await pedirMonto(context,
          titulo: t.fondoInicialTitulo,
          etiqueta: t.fondoInicialPregunta,
          boton: t.abrirTurno,
          permitirCero: true,
          inicial: propuesto);
      if (fondo == null) return;
      try {
        await _motor.abrirTurno(fondo);
      } on TurnoYaAbierto {
        // Otro toque lo abrió primero; seguimos.
      }
      await _motor.agregar(producto);
    }
    if (mounted) setState(() {});
  }

  Future<void> _cambiarCantidad(int indice) async {
    final t = Textos.of(context);
    final linea = _motor.ventaEnCurso.lineas[indice];
    final control = TextEditingController(text: Medidas.formatoNumero(linea.cantidad));
    final texto = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(linea.descripcion),
        content: TextField(
          controller: control,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.cantidad, suffixText: linea.unidad.codigo),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, control.text), child: Text(t.guardar)),
        ],
      ),
    );
    if (texto == null || !mounted) return;
    final cantidad = Medidas.leerCantidad(texto, linea.unidad);
    try {
      if (cantidad == null) throw const CantidadNoPermitida();
      _motor.cambiarCantidad(indice, cantidad);
      setState(() {});
    } on CantidadNoPermitida {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.cantidadNoPermitida)));
    }
  }

  Future<void> _cobrar() async {
    final venta = await showDialog<Venta>(
      context: context,
      builder: (_) => DialogoCobro(motor: _motor),
    );
    if (venta != null) await _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.vender), actions: [
        PopupMenuButton<String>(
          onSelected: (opcion) async {
            if (opcion == 'ventas') {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PantallaVentasDelTurno(motor: _motor)));
              return;
            }
            final dialogo = switch (opcion) {
              'entrada' => DialogoMovimiento(motor: _motor, tipo: TipoMovimiento.entrada),
              'salida' => DialogoMovimiento(motor: _motor, tipo: TipoMovimiento.salida),
              _ => DialogoCorte(motor: _motor),
            };
            await showDialog<Object>(context: context, builder: (_) => dialogo);
            await _cargar();
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'ventas', child: Text(t.ventasDelTurno)),
            PopupMenuItem(value: 'entrada', child: Text(t.entradaDeEfectivo)),
            PopupMenuItem(value: 'salida', child: Text(t.salidaDeEfectivo)),
            PopupMenuItem(value: 'corte', child: Text(t.corteDeCaja)),
          ],
        ),
      ]),
      body: Column(children: [
        if (!_conectado)
          MaterialBanner(
            content: Text(t.sinConexionAviso),
            actions: [TextButton(onPressed: _sincronizar, child: Text(t.reintentar))],
          ),
        if (_pendientesViejas != null)
          MaterialBanner(
            backgroundColor: Theme.of(context).colorScheme.errorContainer,
            content: Text(t.ventasPendientes(_pendientesViejas!)),
            actions: [TextButton(onPressed: _sincronizar, child: Text(t.reintentar))],
          ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t.buscarProducto),
            onChanged: (texto) {
              _busqueda = texto;
              _cargar();
            },
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final p in _productos)
              ListTile(
                title: Text(p.nombre),
                trailing: p.precio == null ? null : Text(formatoQuetzales(p.precio!)),
                onTap: () => _agregar(p),
              ),
          ]),
        ),
        const Divider(height: 1),
        PanelVentaEnCurso(
          venta: _motor.ventaEnCurso,
          alTocarLinea: _cambiarCantidad,
          alQuitarLinea: (i) => setState(() => _motor.quitarLinea(i)),
          alVaciar: () => setState(_motor.vaciar),
          alCobrar: _cobrar,
        ),
      ]),
    );
  }
}

/// La Venta en curso con sus líneas, su total y el botón Cobrar.
class PanelVentaEnCurso extends StatelessWidget {
  const PanelVentaEnCurso({
    super.key,
    required this.venta,
    required this.alTocarLinea,
    required this.alQuitarLinea,
    required this.alVaciar,
    required this.alCobrar,
  });

  final VentaEnCurso venta;
  final void Function(int) alTocarLinea;
  final void Function(int) alQuitarLinea;
  final VoidCallback alVaciar;
  final VoidCallback alCobrar;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final lineas = venta.lineas;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: lineas.isEmpty
              ? Padding(padding: const EdgeInsets.all(12), child: Text(t.ventaVacia))
              : ListView(shrinkWrap: true, children: [
                  for (var i = 0; i < lineas.length; i++)
                    ListTile(
                      dense: true,
                      title: Text(lineas[i].descripcion),
                      subtitle: Text(Medidas.formato(lineas[i].cantidad, lineas[i].unidad)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(formatoQuetzales(lineas[i].total)),
                        IconButton(
                          tooltip: t.quitar,
                          icon: const Icon(Icons.close),
                          onPressed: () => alQuitarLinea(i),
                        ),
                      ]),
                      onTap: () => alTocarLinea(i),
                    ),
                ]),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            TextButton(onPressed: lineas.isEmpty ? null : alVaciar, child: Text(t.vaciar)),
            const Spacer(),
            Text('${t.total}: ${formatoQuetzales(venta.total)}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(width: 12),
            FilledButton(onPressed: lineas.isEmpty ? null : alCobrar, child: Text(t.cobrar)),
          ]),
        ),
      ]),
    );
  }
}

/// Cobro en efectivo: muestra el total, lo recibido y el vuelto.
class DialogoCobro extends StatefulWidget {
  const DialogoCobro({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoCobro> createState() => _DialogoCobroState();
}

class _DialogoCobroState extends State<DialogoCobro> {
  final _recibido = TextEditingController();
  Venta? _cobrada;
  String? _error;

  Dinero get _total => widget.motor.ventaEnCurso.total;

  Future<void> _cobrar() async {
    final t = Textos.of(context);
    final recibido = _recibido.text.trim().isEmpty ? _total : Dinero.leer(_recibido.text);
    if (recibido == null) return;
    try {
      final venta = await widget.motor.cobrar([Pago.efectivo(recibido)]);
      setState(() => _cobrada = venta);
    } on PagoInsuficiente catch (e) {
      setState(() => _error = t.faltaMonto(formatoQuetzales(e.falta)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final cobrada = _cobrada;
    if (cobrada != null) {
      return AlertDialog(
        title: Text(t.ventaCobrada(cobrada.numero)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t.vueltoMonto(formatoQuetzales(cobrada.vuelto)), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          BotonesCompartirTicket(motor: widget.motor, venta: cobrada),
        ]),
        actions: [FilledButton(onPressed: () => Navigator.pop(context, cobrada), child: Text(t.listo))],
      );
    }
    final recibido = Dinero.leer(_recibido.text);
    final vuelto = recibido == null ? null : recibido - _total;
    return AlertDialog(
      title: Text(t.cobrarEnEfectivo),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${t.total}: ${formatoQuetzales(_total)}', style: Theme.of(context).textTheme.titleLarge),
        TextField(
          controller: _recibido,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.recibido, prefixText: 'Q', hintText: _total.quetzales.toStringAsFixed(2)),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _cobrar(),
        ),
        const SizedBox(height: 8),
        if (vuelto != null && !vuelto.esNegativo) Text(t.vueltoMonto(formatoQuetzales(vuelto))),
        if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _cobrar, child: Text(t.cobrar)),
      ],
    );
  }
}

/// Pide un monto en quetzales. Devuelve null si se cancela.
Future<Dinero?> pedirMonto(
  BuildContext context, {
  required String titulo,
  required String etiqueta,
  required String boton,
  bool permitirCero = false,
  Dinero? inicial,
}) {
  final control = TextEditingController(text: inicial?.quetzales.toStringAsFixed(2));
  return showDialog<Dinero>(
    context: context,
    builder: (context) {
      final t = Textos.of(context);
      void aceptar() {
        final monto = control.text.trim().isEmpty && permitirCero ? Dinero.cero : Dinero.leer(control.text);
        if (monto == null || monto.esNegativo || (!permitirCero && monto.esCero)) return;
        Navigator.pop(context, monto);
      }

      return AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: control,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: etiqueta, prefixText: 'Q', hintText: permitirCero ? '0.00' : null),
          onSubmitted: (_) => aceptar(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: aceptar, child: Text(boton)),
        ],
      );
    },
  );
}
