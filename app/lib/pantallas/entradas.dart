import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'lista_de_compras.dart';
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

  Future<void> _ponerCosto(SinCosto linea) async {
    await abrirHoja<void>(
      context,
      widget.caja,
      _PonerCosto(inventario: _inventario, linea: linea),
    );
    if (mounted) _cargar(); // también si otro ya lo había puesto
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
          // La que se acaba de cargar: quizá ya tiene el costo que le faltaba.
          (_, _, final abierta?) => _detalle(
            textos,
            datos.entradas.where((e) => e.id == abierta.id).firstOrNull ??
                abierta,
          ),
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
      if (datos.sinCosto.isNotEmpty) ...[
        EncabezadoDeGrupo(
          textos.entradasSinCosto,
          cuantas: '${datos.sinCosto.length}',
        ),
        for (final linea in datos.sinCosto)
          Fila(
            titulo: '${cantidad(linea.cantidad)} × ${linea.nombre}',
            detalle: [
              fecha(linea.fecha),
              if (linea.encargoId != null) textos.apartadoDeEncargo,
              if (linea.deQuien != '') linea.deQuien,
            ].join(' · '),
            derecha: OutlinedButton(
              onPressed: () => _ponerCosto(linea),
              child: Text(textos.ponerCosto),
            ),
          ),
        EncabezadoDeGrupo(textos.entradas),
      ],
      if (datos.entradas.isEmpty) Vacio(textos.entradasVacio),
      for (final entrada in datos.entradas)
        Fila(
          titulo: _origen(textos, entrada),
          detalle:
              '${fecha(entrada.fecha)} · '
              '${[for (final l in entrada.lineas) nombreDelProducto(textos, widget.caja, l.productoId)].join(', ')}',
          derecha: entrada.sinCosto == entrada.lineas.length
              ? Text(
                  textos.sinCosto,
                  style: Theme.of(context).textTheme.bodyMedium,
                )
              : _monto(entrada.total),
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
            detalle: switch (linea.costo) {
              final costo? =>
                '${cantidad(linea.cantidad)} × ${quetzales(costo)}',
              null => cantidad(linea.cantidad),
            },
            derecha: switch (linea.total) {
              final total? => _monto(total),
              null => Text(
                textos.sinCosto,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            },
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
        if (entrada.sinCosto > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(textos.cosasSinPrecio(entrada.sinCosto)),
          ),
      ],
    );
  }

  String _origen(Textos textos, Entrada entrada) {
    if (entrada.deQuien != '') return entrada.deQuien;
    // La Entrada que nace de cancelar lleva el id de la cancelación.
    final cancelado = widget.caja.encargos.lista
        .where((e) => e.cancelacion?.id == entrada.id)
        .firstOrNull;
    return cancelado == null
        ? textos.entradaSinOrigen
        : textos.entradaDeCancelado(nombreDelCliente(widget.caja, cancelado));
  }

  Widget _monto(Decimal monto) =>
      Text(quetzales(monto), style: Theme.of(context).textTheme.titleSmall);
}

/// Lo que costó algo que llegó en un Viaje sin precio. Pide conexión.
class _PonerCosto extends StatefulWidget {
  const _PonerCosto({required this.inventario, required this.linea});

  final Inventario inventario;
  final SinCosto linea;

  @override
  State<_PonerCosto> createState() => _PonerCostoState();
}

class _PonerCostoState extends State<_PonerCosto> {
  String _costo = '';
  bool _guardando = false;
  String? _error;

  Future<void> _guardar(Decimal costo) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.inventario.completarCosto(widget.linea, costo);
      if (!mounted) return;
      avisar(context, Textos.of(context).costoGuardado);
      Navigator.pop(context);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = textoDeError(Textos.of(context), error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final costo = leerNumero(_costo);
    return Hoja(
      titulo: textos.ponerCosto,
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: textos.guardarCosto,
        alTocar: costo == null || _guardando ? null : () => _guardar(costo),
      ),
      contenido: [
        Text(
          '${cantidad(widget.linea.cantidad)} × ${widget.linea.nombre}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Bloqueable(
          bloqueado: _guardando,
          child: Campo(
            etiqueta: textos.costoCadaUno,
            inicial: '',
            numero: true,
            invalido: _costo.trim().isNotEmpty && costo == null,
            alCambiar: (t) => setState(() => _costo = t),
          ),
        ),
      ],
    );
  }
}
