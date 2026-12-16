import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/diseno_caja.dart';
import '../caja/motor_caja.dart';
import '../caja/venta.dart';
import '../catalogo/conteos_remotos.dart';
import '../catalogo/producto.dart';
import '../dominio/dinero.dart';
import '../dominio/medidas.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'abono.dart';
import 'autorizacion.dart';
import 'buscar_venta.dart';
import 'catalogo_caja.dart';
import 'compartir_ticket.dart';
import 'conteos.dart';
import 'disposicion_caja.dart';
import 'entrar_con_pin.dart';
import 'hoja_forma_de_venta.dart';
import 'receptor.dart';
import 'turno.dart';
import 'ventas_del_turno.dart';
import 'aviso_estado_de_pago.dart';

/// La pantalla de caja: Productos con buscador y la Venta en curso. Funciona sin conexión.
///
/// Toda la lógica está en el [MotorCaja]; esta pantalla solo la muestra.
class PantallaCaja extends StatefulWidget {
  const PantallaCaja({super.key, required this.motor, this.alCambiarUsuario});

  final MotorCaja motor;

  /// Para que el resto de la app sepa quién usa la Caja ahora.
  final VoidCallback? alCambiarUsuario;

  @override
  State<PantallaCaja> createState() => _PantallaCajaState();
}

class _PantallaCajaState extends State<PantallaCaja> {
  List<Producto> _productos = const [];
  List<Categoria> _categorias = const [];
  DisenoCaja _diseno = const DisenoCaja();
  String _busqueda = '';
  bool _conectado = true;
  int? _pendientesViejas;
  EstadoDePago _estadoDePago = EstadoDePago.normal;
  int? _diasParaSoloConsulta;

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

  bool _turnoDesdeAyer = false;

  Future<void> _cargar() async {
    final productos = _busqueda.isEmpty ? await _motor.productos() : await _motor.buscar(_busqueda);
    final pendientes = await _motor.avisoSinSincronizar();
    final categorias = await _motor.categorias();
    final diseno = await _motor.diseno();
    final desdeAyer = await _motor.turnoDesdeAyer();
    final config = await _motor.configuracion();
    if (mounted) {
      setState(() {
        _estadoDePago = config?.estadoDePago ?? EstadoDePago.normal;
        _diasParaSoloConsulta = config?.diasParaSoloConsulta;
        _turnoDesdeAyer = desdeAyer;
        _productos = productos;
        _categorias = categorias;
        _diseno = diseno;
        _pendientesViejas = pendientes;
      });
    }
  }

  /// Un Producto por pieza sin Presentaciones se agrega con un toque; los demás abren la hoja de formas de venta.
  Future<void> _tocarProducto(Producto producto) async {
    if (producto.seAgregaConUnToque) return _agregar(() => _motor.agregar(producto));
    if (producto.precioAlVender) return _tocarProductoConPrecio(producto);
    final seleccion = await showModalBottomSheet<SeleccionDeForma>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: HojaFormaDeVenta(producto: producto, alConfirmar: (s) => Navigator.pop(context, s)),
        ),
      ),
    );
    if (seleccion == null) return;
    await _agregar(() => seleccion.monto != null
        ? _motor.agregarPorMonto(seleccion.forma, seleccion.monto!)
        : _motor.agregarForma(seleccion.forma, seleccion.cantidad!));
  }

  /// Lo que manda el lector de código de barras (o Enter en el buscador).
  Future<void> _escanear(String codigo) async {
    try {
      await _agregar(() => _motor.escanear(codigo));
    } on CodigoNoRegistrado catch (e) {
      if (!mounted) return;
      final t = Textos.of(context);
      final puede = _motor.usuario?.esDueno == true || ((await _motor.configuracion())?.altaRapidaAlVender ?? false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t.codigoNoRegistrado),
        action: puede ? SnackBarAction(label: t.altaRapida, onPressed: () => _altaRapida(e.codigo)) : null,
      ));
    } on PrecioAlVenderEscaneado catch (e) {
      await _tocarProducto(e.producto);
    }
  }

  /// Alta rápida: nombre, precio y Unidad base; el Cajero, con Autorización del Dueño. Funciona sin conexión.
  Future<void> _altaRapida(String codigo) async {
    final t = Textos.of(context);
    final datos = await showDialog<(String, Dinero, Unidad)>(context: context, builder: (_) => DialogoAltaRapida(codigo: codigo));
    if (datos == null || !mounted) return;
    Autorizacion? autorizacion;
    if (_motor.usuario?.esDueno != true) {
      autorizacion = await pedirAutorizacion(context, _motor, accion: t.altaRapida);
      if (autorizacion == null) return;
    }
    await _agregar(() => _motor.altaRapida(codigo: codigo, nombre: datos.$1, precio: datos.$2, unidad: datos.$3, autorizacion: autorizacion));
    await _cargar();
  }

  Future<void> _tocarProductoConPrecio(Producto producto) async {
    final resultado = await showDialog<(Dinero, String)>(
      context: context,
      builder: (_) => DialogoPrecioAlVender(producto: producto),
    );
    if (resultado == null) return;
    return _agregar(() => _motor.agregarConPrecio(producto, resultado.$1, nota: resultado.$2));
  }

  /// Agrega a la Venta. Si no hay Turno, pide el Fondo inicial, abre el Turno y sigue.
  Future<void> _agregar(Future<void> Function() agregar) async {
    try {
      await agregar();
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
      } on NegocioEnSoloConsulta {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.soloConsultaNoVende)));
        return;
      }
      await agregar();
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
          TextButton(onPressed: () => Navigator.pop(context, _cambiarPrecioOpcion), child: Text(t.cambiarPrecio)),
          TextButton(onPressed: () => Navigator.pop(context, _descuentoOpcion), child: Text(t.descuento)),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, control.text), child: Text(t.guardar)),
        ],
      ),
    );
    if (texto == null || !mounted) return;
    if (texto == _cambiarPrecioOpcion || texto == _descuentoOpcion) return _precioODescuento(indice, texto == _descuentoOpcion);
    final cantidad = Medidas.leerCantidad(texto, linea.unidad);
    try {
      if (cantidad == null) throw const CantidadNoPermitida();
      _motor.cambiarCantidad(indice, cantidad);
      setState(() {});
    } on CantidadNoPermitida {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.cantidadNoPermitida)));
    }
  }

  static const _cambiarPrecioOpcion = '\u0000precio';
  static const _descuentoOpcion = '\u0000descuento';

  /// Cambiar el precio o dar un descuento, con Autorización del Dueño (también sin conexión).
  Future<void> _precioODescuento(int indice, bool esDescuento) async {
    final t = Textos.of(context);
    final linea = _motor.ventaEnCurso.lineas[indice];
    final monto = await pedirMonto(context,
        titulo: linea.descripcion,
        etiqueta: esDescuento ? t.descuentoEnQuetzales : t.precioPorUnidadNuevo(linea.unidad.nombre),
        boton: t.aceptar,
        inicial: esDescuento ? null : linea.precioCobrado ?? linea.precio);
    if (monto == null || !mounted) return;
    final autorizacion = await pedirAutorizacion(context, _motor, accion: esDescuento ? t.descuento : t.cambiarPrecio);
    if (autorizacion == null || !mounted) return;
    try {
      esDescuento ? _motor.darDescuento(indice, monto, autorizacion) : _motor.cambiarPrecio(indice, monto, autorizacion);
      setState(() {});
    } on MontoInvalido {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.montoInvalido)));
    }
  }

  Future<void> _cobrar() async {
    final venta = await showDialog<Venta>(
      context: context,
      builder: (_) => DialogoCobro(motor: _motor),
    );
    if (venta != null) await _cargar();
  }

  Widget _panelVenta({required double alto, VoidCallback? alCambiar}) {
    void cambio(VoidCallback accion) {
      setState(accion);
      alCambiar?.call();
    }

    return PanelVentaEnCurso(
      venta: _motor.ventaEnCurso,
      altoMaximo: alto,
      alTocarLinea: (i) async {
        await _cambiarCantidad(i);
        alCambiar?.call();
      },
      alQuitarLinea: (i) => cambio(() => _motor.quitarLinea(i)),
      alVaciar: () => cambio(_motor.vaciar),
      alCobrar: () async {
        await _cobrar();
        alCambiar?.call();
      },
    );
  }

  /// En celular, la barra de abajo abre la Venta en curso en una hoja.
  Future<void> _abrirVenta() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (hoja) => StatefulBuilder(
        builder: (hoja, refrescar) => SafeArea(
          child: _panelVenta(alto: MediaQuery.sizeOf(hoja).height * 0.7, alCambiar: () {
            if (_motor.ventaEnCurso.lineas.isEmpty) {
              Navigator.pop(hoja);
            } else {
              refrescar(() {});
            }
          }),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final usuario = _motor.usuario;
    if (usuario == null) {
      return Scaffold(
        appBar: AppBar(title: Text(t.vender)),
        body: EntrarConPin(motor: _motor, alEntrar: () {
          setState(() {});
          widget.alCambiarUsuario?.call();
        }),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(t.vender), actions: [
        // "Cambiar Usuario" siempre a la vista, con el nombre de quien está.
        TextButton.icon(
          onPressed: () {
            setState(_motor.cambiarUsuario);
            widget.alCambiarUsuario?.call();
          },
          icon: const Icon(Icons.switch_account_outlined),
          label: Text(t.cambiarUsuarioDe(usuario.nombre)),
        ),
        PopupMenuButton<String>(
          onSelected: (opcion) async {
            if (opcion == 'pin') {
              final cambiado = await showDialog<bool>(context: context, builder: (_) => DialogoCambiarPin(motor: _motor));
              if (cambiado == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.pinCambiado)));
              }
              return;
            }
            if (opcion == 'buscarVenta') {
              await showDialog<void>(context: context, builder: (_) => DialogoBuscarVenta(motor: _motor));
              return;
            }
            if (opcion == 'conteos') {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaConteos(
                  conteos: ConteosRemotos(_motor.api),
                  esDueno: _motor.usuario?.esDueno ?? false,
                  productos: _motor.productos,
                  categorias: _motor.categorias,
                ),
              ));
              return;
            }
            if (opcion == 'abono') {
              await showDialog<Object>(
                context: context,
                builder: (_) => DialogoAbono(motor: _motor, cliente: _motor.ventaEnCurso.cliente),
              );
              return;
            }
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
            PopupMenuItem(value: 'abono', child: Text(t.abono)),
            PopupMenuItem(value: 'conteos', child: Text(t.conteos)),
            PopupMenuItem(value: 'ventas', child: Text(t.ventasDelTurno)),
            PopupMenuItem(value: 'entrada', child: Text(t.entradaDeEfectivo)),
            PopupMenuItem(value: 'salida', child: Text(t.salidaDeEfectivo)),
            PopupMenuItem(value: 'corte', child: Text(t.corteDeCaja)),
            PopupMenuItem(value: 'buscarVenta', child: Text(t.buscarVentaPorNumero)),
            PopupMenuItem(value: 'pin', child: Text(t.cambiarMiPin)),
          ],
        ),
      ]),
      body: Column(children: [
        AvisoEstadoDePago(estado: _estadoDePago, diasParaSoloConsulta: _diasParaSoloConsulta),
        if (!_conectado)
          MaterialBanner(
            content: Text(t.sinConexionAviso),
            actions: [TextButton(onPressed: _sincronizar, child: Text(t.reintentar))],
          ),
        if (_turnoDesdeAyer)
          MaterialBanner(
            content: Text(t.turnoDesdeAyer),
            actions: [
              TextButton(
                onPressed: () async {
                  await showDialog<Object>(context: context, builder: (_) => DialogoCorte(motor: _motor));
                  await _cargar();
                },
                child: Text(t.hacerCorte),
              ),
              TextButton(onPressed: () => setState(() => _turnoDesdeAyer = false), child: Text(t.seguirVendiendo)),
            ],
          ),
        if (_pendientesViejas != null)
          MaterialBanner(
            backgroundColor: Theme.of(context).colorScheme.errorContainer,
            content: Text(t.ventasPendientes(_pendientesViejas!)),
            actions: [TextButton(onPressed: _sincronizar, child: Text(t.reintentar))],
          ),
        Expanded(
          child: DisposicionCaja(
            catalogo: CatalogoCaja(
              diseno: _diseno,
              productos: _productos,
              categorias: _categorias,
              alTocar: _tocarProducto,
              alEscanear: _escanear,
              alBuscar: (texto) {
                _busqueda = texto;
                _cargar();
              },
            ),
            ventaEnCurso: _panelVenta(alto: double.infinity),
            lineas: _motor.ventaEnCurso.lineas.length,
            total: _motor.ventaEnCurso.total,
            alCobrar: _cobrar,
            alAbrirVenta: _abrirVenta,
          ),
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
    this.altoMaximo = 280,
  });

  final VentaEnCurso venta;
  final double altoMaximo;
  final void Function(int) alTocarLinea;
  final void Function(int) alQuitarLinea;
  final VoidCallback alVaciar;
  final VoidCallback alCobrar;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final lineas = venta.lineas;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: altoMaximo),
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

/// Cobro con uno o varios métodos de pago. El vuelto sale solo del efectivo.
class DialogoCobro extends StatefulWidget {
  const DialogoCobro({super.key, required this.motor});

  final MotorCaja motor;

  @override
  State<DialogoCobro> createState() => _DialogoCobroState();
}

class _FilaPago {
  _FilaPago(this.metodo, String monto) : monto = TextEditingController(text: monto);
  MetodoPago metodo;
  final TextEditingController monto;
  final referencia = TextEditingController();
  String? foto;
}

class _DialogoCobroState extends State<DialogoCobro> {
  List<MetodoPago> _metodos = const [];
  final _filas = <_FilaPago>[];
  Venta? _cobrada;
  String? _error;

  Dinero get _total => widget.motor.ventaEnCurso.total;

  @override
  void initState() {
    super.initState();
    widget.motor.metodosDePago().then((metodos) {
      if (!mounted) return;
      setState(() {
        _metodos = metodos;
        _filas.add(_FilaPago(metodos.first, ''));
      });
    });
  }

  Dinero _montoDe(_FilaPago fila) => Dinero.leer(fila.monto.text) ?? Dinero.cero;

  Dinero get _pagado => _filas.fold(Dinero.cero, (s, f) => s + _montoDe(f));

  Future<void> _tomarFoto(_FilaPago fila) async {
    final archivos = await FilePicker.pickFiles(type: FileType.image);
    if (archivos.isEmpty) return;
    final ruta = await widget.motor.fotos.guardar(await archivos.single.readAsBytes());
    setState(() => fila.foto = ruta);
  }

  Future<void> _cobrar() async {
    // Con una sola fila vacía se cobra el total exacto.
    final pagos = [
      for (final f in _filas)
        Pago(
          metodo: f.metodo.nombre,
          monto: _filas.length == 1 && f.monto.text.trim().isEmpty ? _total : _montoDe(f),
          recibido: f.metodo.nombre == Pago.metodoEfectivo
              ? (_filas.length == 1 && f.monto.text.trim().isEmpty ? _total : _montoDe(f))
              : null,
          comprobante: f.metodo.pideComprobante
              ? ComprobantePago(referencia: f.referencia.text.trim().isEmpty ? null : f.referencia.text.trim(), foto: f.foto)
              : null,
        ),
    ];
    await _intentarCobro(pagos);
  }

  Future<void> _intentarCobro(List<Pago> pagos, {Autorizacion? sobreLimite}) async {
    final t = Textos.of(context);
    final motor = widget.motor;
    try {
      final venta = await motor.cobrar(pagos, sobreLimite: sobreLimite);
      setState(() => _cobrada = venta);
    } on LimiteDeFiadoExcedido catch (e) {
      setState(() => _error = t.limiteExcedido(formatoQuetzales(e.sePuedeFiar)));
      final autorizar = await _preguntar(t.limiteExcedido(formatoQuetzales(e.sePuedeFiar)), t.autorizarSobreLimite);
      if (!autorizar || !mounted) return;
      final autorizacion = await pedirAutorizacion(context, motor, accion: t.pasarLimite);
      if (autorizacion != null) await _intentarCobro(pagos, sobreLimite: autorizacion);
    } on GuiaPendiente {
      setState(() => _error = t.guiaPendienteVender);
    } on NegocioEnSoloConsulta {
      setState(() => _error = t.soloConsultaNoVende);
    } on PagoInsuficiente catch (e) {
      setState(() => _error = t.faltaMonto(formatoQuetzales(e.falta)));
    } on FaltaComprobante catch (e) {
      setState(() => _error = t.faltaComprobante(e.metodo));
    } on PagoInvalido catch (e) {
      setState(() => _error = e.motivo);
    } on FiadoSinCliente {
      setState(() => _error = t.fiadoSinCliente);
    } on ClienteNoPuedeFiar {
      final cliente = motor.ventaEnCurso.cliente;
      setState(() => _error = t.clienteSinFiado);
      if (cliente == null || !await _preguntar(t.clienteSinFiado, t.activarFiado) || !mounted) return;
      final autorizacion = await pedirAutorizacion(context, motor, accion: t.activarFiadoAccion);
      if (autorizacion == null) return;
      await motor.activarFiado(cliente, autorizacion);
      setState(() => _error = null);
      await _intentarCobro(pagos, sobreLimite: sobreLimite);
    }
  }

  /// Lo fiado en este cobro que pasa del Límite del Cliente: el aviso se ve antes de cobrar.
  Dinero get _excesoDeLimite {
    var fiado = Dinero.cero;
    for (final f in _filas) {
      if (f.metodo.nombre != Pago.metodoFiado) continue;
      fiado += _filas.length == 1 && f.monto.text.trim().isEmpty ? _total : _montoDe(f);
    }
    return widget.motor.excesoDeLimite(fiado);
  }

  Future<bool> _preguntar(String mensaje, String accion) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(mensaje),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(Textos.of(context).cancelar)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(accion)),
          ],
        ),
      ) ??
      false;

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
    final diferencia = _pagado - _total;
    return AlertDialog(
      title: Text('${t.cobrarVenta} ${formatoQuetzales(_total)}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            // A quién se le vende: CF por defecto; desde Q2,500 avisa que hace falta NIT o CUI, sin bloquear.
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(textoReceptor(t, widget.motor.ventaEnCurso.receptor)),
              subtitle: widget.motor.ventaEnCurso.cliente == null ? null : Text(textoSaldo(t, widget.motor.ventaEnCurso.cliente!)),
              trailing: TextButton(
                onPressed: () async {
                  await showDialog<void>(context: context, builder: (_) => DialogoReceptor(motor: widget.motor));
                  setState(() {});
                },
                child: Text(t.cambiar),
              ),
            ),
            if (widget.motor.avisoNitOCui)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(t.avisoNitOCui, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            for (final fila in _filas) ...[
              Row(children: [
                Expanded(
                  child: DropdownButton<MetodoPago>(
                    value: fila.metodo,
                    isExpanded: true,
                    items: [for (final m in _metodos) DropdownMenuItem(value: m, child: Text(m.nombre))],
                    onChanged: (m) => setState(() => fila.metodo = m!),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: fila.monto,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(prefixText: 'Q', hintText: _filas.length == 1 ? _total.quetzales.toStringAsFixed(2) : null),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ),
                if (_filas.length > 1)
                  IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _filas.remove(fila))),
              ]),
              if (fila.metodo.pideComprobante)
                Row(children: [
                  Expanded(child: TextField(controller: fila.referencia, decoration: InputDecoration(labelText: t.referencia))),
                  TextButton.icon(
                    onPressed: () => _tomarFoto(fila),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(fila.foto == null ? t.foto : t.fotoLista),
                  ),
                ]),
            ],
            if (_metodos.length > 1)
              TextButton(
                onPressed: () => setState(() {
                  final falta = _total - _pagado;
                  _filas.add(_FilaPago(_metodos.first, falta.esNegativo ? '' : falta.quetzales.toStringAsFixed(2)));
                }),
                child: Text(t.agregarMetodo),
              ),
            if (_filas.length > 1 || _filas.first.monto.text.isNotEmpty)
              Text(diferencia.esNegativo ? t.faltaMonto(formatoQuetzales(-diferencia)) : t.vueltoMonto(formatoQuetzales(diferencia))),
            if (_excesoDeLimite case final exceso when !exceso.esCero && _error == null)
              Text(t.avisoSobreLimite(formatoQuetzales(exceso)), style: TextStyle(color: Theme.of(context).colorScheme.tertiary)),
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
        ),
      ),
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

/// Precio al vender: el Cajero escribe el total de la línea (partiendo del sugerido) y una nota opcional.
class DialogoPrecioAlVender extends StatefulWidget {
  const DialogoPrecioAlVender({super.key, required this.producto});

  final Producto producto;

  @override
  State<DialogoPrecioAlVender> createState() => _DialogoPrecioAlVenderState();
}

class _DialogoPrecioAlVenderState extends State<DialogoPrecioAlVender> {
  late final _total = TextEditingController(text: widget.producto.precioSugerido?.quetzales.toStringAsFixed(2));
  final _nota = TextEditingController();
  String? _error;

  void _aceptar() {
    final total = Dinero.leer(_total.text);
    if (total == null || total.esCero || total.esNegativo) {
      setState(() => _error = Textos.of(context).noAceptaCero);
      return;
    }
    Navigator.pop(context, (total, _nota.text));
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return AlertDialog(
      title: Text(widget.producto.nombre),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: _total,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.totalDeLaLinea, prefixText: 'Q', errorText: _error),
        ),
        TextField(controller: _nota, decoration: InputDecoration(labelText: t.notaOpcional), onSubmitted: (_) => _aceptar()),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(onPressed: _aceptar, child: Text(t.agregar)),
      ],
    );
  }
}

/// Nombre, precio y Unidad base de un Producto nuevo, desde un código no registrado.
class DialogoAltaRapida extends StatefulWidget {
  const DialogoAltaRapida({super.key, required this.codigo});

  final String codigo;

  @override
  State<DialogoAltaRapida> createState() => _DialogoAltaRapidaState();
}

class _DialogoAltaRapidaState extends State<DialogoAltaRapida> {
  final _nombre = TextEditingController();
  final _precio = TextEditingController();
  Unidad _unidad = Unidades.predefinidas.first;

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final precio = Dinero.leer(_precio.text);
    return AlertDialog(
      title: Text(t.altaRapida),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.codigo),
        TextField(controller: _nombre, autofocus: true, decoration: InputDecoration(labelText: t.nombre), onChanged: (_) => setState(() {})),
        TextField(
          controller: _precio,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: t.precioPorUnidadNuevo(_unidad.nombre), prefixText: 'Q'),
          onChanged: (_) => setState(() {}),
        ),
        DropdownButton<Unidad>(
          value: _unidad,
          isExpanded: true,
          items: [for (final u in Unidades.predefinidas) DropdownMenuItem(value: u, child: Text(u.nombre))],
          onChanged: (u) => setState(() => _unidad = u!),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
        FilledButton(
          onPressed: _nombre.text.trim().isEmpty || precio == null || precio.esCero
              ? null
              : () => Navigator.pop(context, (_nombre.text.trim(), precio, _unidad)),
          child: Text(t.agregar),
        ),
      ],
    );
  }
}
