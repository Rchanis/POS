import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'errores.dart';
import 'nueva_entrada.dart';
import 'piezas.dart';

/// Mercadería que llega. Solo el Dueño, con Compras encendida o apagada. Pide conexión.
class Entradas extends StatefulWidget {
  const Entradas({super.key, required this.caja});

  final Caja caja;

  @override
  State<Entradas> createState() => _EntradasState();
}

class _EntradasState extends State<Entradas> {
  late bool _conCompras;
  late Future<DatosDeEntradas> _datos;
  Entrada? _abierta;
  bool _escribiendo = false;

  Inventario get _inventario => widget.caja.inventario;

  Future<DatosDeEntradas> _pedir() =>
      _inventario.entradas()..ignore(); // lo muestra Cargado

  void _cargar() => setState(() {
    _datos = _pedir();
  });

  @override
  void initState() {
    super.initState();
    _conCompras = widget.caja.encendida(Funcion.compras);
    _datos = _pedir();
    _inventario.addListener(_alGuardar);
  }

  @override
  void dispose() {
    _inventario.removeListener(_alGuardar);
    super.dispose();
  }

  /// También si se empezó a guardar antes de salir de la pantalla y volver.
  void _alGuardar() {
    final guardada = !_inventario.guardando && _inventario.borrador == null;
    guardada ? _cargar() : setState(() {});
  }

  @override
  void didUpdateWidget(Entradas anterior) {
    super.didUpdateWidget(anterior);
    final conCompras = widget.caja.encendida(Funcion.compras);
    if (conCompras == _conCompras) return;
    _conCompras = conCompras;
    _datos = _pedir();
  }

  Future<void> _guardar() async {
    try {
      final guardada = await _inventario.registrar(_inventario.borrador!);
      if (!mounted) return;
      avisar(context, Textos.of(context).entradaGuardada);
      setState(() {
        _abierta = guardada;
        _escribiendo = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      avisarError(context, error);
      if (error is Rechazo) {
        _cargar();
        // Quizá encendieron o apagaron Compras en otro dispositivo.
        await widget.caja.sincronizar();
      }
    }
  }

  void _descartar() => setState(() {
    _inventario.borrador = null;
    _escribiendo = false;
  });

  @override
  Widget build(BuildContext context) {
    final guardando = _inventario.guardando;
    final textos = Textos.of(context);
    return Cargado(
      futuro: _datos,
      reintentar: _cargar,
      construir: (datos) => PantallaConPanel(
        panelAbierto:
            (_escribiendo && _inventario.borrador != null) || _abierta != null,
        alVolver: () => setState(() {
          _escribiendo = false;
          _abierta = null;
        }),
        contenido: _lista(textos, datos),
        panel: switch ((_escribiendo, _inventario.borrador, _abierta)) {
          (true, final borrador?, _) => NuevaEntrada(
            key: ValueKey(borrador.id),
            caja: widget.caja,
            datos: datos,
            borrador: borrador,
            alGuardar: guardando ? null : _guardar,
            alDescartar: guardando ? null : _descartar,
          ),
          (_, _, final abierta?) => _detalle(textos, abierta),
          _ => Vacio(textos.entradasPanelVacio),
        },
      ),
    );
  }

  Widget _lista(Textos textos, DatosDeEntradas datos) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(14),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: () => setState(() {
              _inventario.borrador ??= BorradorDeEntrada();
              _escribiendo = true;
            }),
            style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              _inventario.borrador == null
                  ? textos.nuevaEntrada
                  : textos.seguirEntrada,
            ),
          ),
        ),
      ),
      const Divider(),
      if (datos.entradas.isEmpty) Vacio(textos.entradasVacio),
      for (final entrada in datos.entradas)
        Fila(
          titulo: _origen(textos, entrada),
          detalle:
              '${fecha(entrada.fecha)} · '
              '${[for (final l in entrada.lineas) nombreDelProducto(textos, widget.caja, l.productoId)].join(', ')}',
          derecha: _monto(entrada.total),
          elegida: !_escribiendo && entrada.id == _abierta?.id,
          alTocar: () => setState(() {
            _abierta = entrada;
            _escribiendo = false;
          }),
        ),
    ],
  );

  Widget _detalle(Textos textos, Entrada entrada) {
    final estilos = Theme.of(context).textTheme;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(_origen(textos, entrada), style: estilos.titleMedium),
              Text(fecha(entrada.fecha), style: estilos.bodyMedium),
              if (entrada.nota != '')
                Text(entrada.nota, style: estilos.bodyLarge),
            ],
          ),
        ),
        const Divider(),
        for (final linea in entrada.lineas)
          Fila(
            titulo: nombreDelProducto(textos, widget.caja, linea.productoId),
            detalle: '${cantidad(linea.cantidad)} × ${quetzales(linea.costo)}',
            derecha: _monto(linea.total),
          ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(textos.total, style: estilos.titleMedium),
              Text(quetzales(entrada.total), style: estilos.titleMedium),
            ],
          ),
        ),
      ],
    );
  }

  String _origen(Textos textos, Entrada entrada) =>
      entrada.deQuien == '' ? textos.entradaSinOrigen : entrada.deQuien;

  Widget _monto(Decimal monto) =>
      Text(quetzales(monto), style: Theme.of(context).textTheme.titleSmall);
}
