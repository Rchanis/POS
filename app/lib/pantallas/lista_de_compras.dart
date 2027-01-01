import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/cola.dart';
import '../caja/compras_de_caja.dart';
import '../caja/dinero_del_viaje.dart';
import '../caja/encargo.dart';
import '../caja/lista_de_compras.dart';
import '../formato.dart';
import '../tema.dart';
import '../textos/textos.dart';
import 'codigo_del_proveedor.dart';
import 'confirmar_precio.dart';
import 'con_panel.dart';
import 'dinero_del_viaje.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';

/// Lo que falta comprar, por Proveedor. Se usa de pie en una tienda y sin señal: todo se marca con un toque.
class ListaDeCompras extends StatefulWidget {
  const ListaDeCompras({super.key, required this.caja});

  final Caja caja;

  @override
  State<ListaDeCompras> createState() => _ListaDeComprasState();
}

class _ListaDeComprasState extends State<ListaDeCompras> {
  /// En celular, el panel del Viaje en lugar de la lista.
  bool _viendoViaje = false;

  @override
  Widget build(BuildContext context) {
    final caja = widget.caja;
    final textos = Textos.of(context);
    if (caja.compras.datos == null) {
      return ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(textos.listaSinBajar),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: caja.sincronizar,
              child: Text(textos.reintentar),
            ),
          ),
        ],
      );
    }
    final cosas = caja.compras.cosas;
    final grupos = caja.compras.grupos;
    final noHabia = [
      for (final c in cosas)
        if (c.estado == EstadoEnLista.noHabia) c,
    ];
    final van = [for (final (_, suyas) in grupos) ...suyas];
    final resumen = caja.compras.dinero.resumen;
    return PantallaConPanel(
      panel: PanelDelViaje(caja: caja),
      panelAbierto: _viendoViaje,
      alVolver: () => setState(() => _viendoViaje = false),
      contenido: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                if (cosas.isEmpty)
                  Vacio(
                    caja.encendida(Funcion.encargos)
                        ? textos.listaVacia
                        : textos.listaVaciaSinEncargos,
                  ),
                for (final (proveedor, suyas) in grupos) ...[
                  EncabezadoDeGrupo(
                    proveedor?.nombre ?? textos.sinProveedor,
                    cuantas: textos.compradoDe(
                      suyas.where((c) => c.comprada).length,
                      suyas.length,
                    ),
                  ),
                  for (final c in suyas) _FilaDeCosa(caja: caja, cosa: c),
                ],
                if (noHabia.isNotEmpty) ...[
                  EncabezadoDeGrupo(textos.noHabia),
                  for (final c in noHabia)
                    Fila(
                      titulo: _conCantidad(c.cantidad, c.nombre),
                      detalle: textos.quedaParaElProximo,
                      derecha: OutlinedButton(
                        onPressed: () =>
                            _intentar(context, caja.compras.regresar(c)),
                        child: Text(textos.regresarALaLista),
                      ),
                    ),
                ],
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 48),
                      ),
                      onPressed: () =>
                          abrirHoja<void>(context, caja, _Agregar(caja: caja)),
                      child: Text(textos.agregarParaLaTienda),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!esComputadora(context)) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Dato(
                          textos.compradoDe(
                            van.where((c) => c.comprada).length,
                            van.length,
                          ),
                          quetzales(resumen.comprado),
                        ),
                        if (resumen.sinPrecio > 0)
                          Text(
                            textos.cosasSinPrecio(resumen.sinPrecio),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() => _viendoViaje = true),
                    child: Text(textos.verViaje),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _conCantidad(Decimal? cuanto, String nombre) =>
    cuanto == null ? nombre : '${cantidad(cuanto)} × $nombre';

/// Espera el cambio, que ya se ve, y dice si el servidor contestó que no.
Future<void> _intentar(BuildContext context, Future<void> cambio) async {
  final avisos = ScaffoldMessenger.of(context);
  final textos = Textos.of(context);
  try {
    await cambio;
  } on Exception catch (error) {
    avisos.showSnackBar(SnackBar(content: Text(textoDeError(textos, error))));
  }
}

/// El nombre de un grupo, con un dato opcional a la derecha.
class EncabezadoDeGrupo extends StatelessWidget {
  const EncabezadoDeGrupo(this.nombre, {super.key, this.cuantas = ''});

  final String nombre;
  final String cuantas;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Row(
          children: [
            Expanded(child: Text(nombre, style: estilos.titleSmall)),
            Text(cuantas, style: estilos.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// Para quién es y, si su Encargo cambió, qué pasó.
String _paraQuien(Textos textos, Caja caja, CosaPorComprar cosa) {
  final (encargo, linea) = (cosa.encargo, cosa.linea);
  if (encargo == null || linea == null || !caja.encendida(Funcion.encargos)) {
    return textos.paraLaTienda;
  }
  return textos.paraCliente(
    nombreDelCliente(caja, encargo),
    quetzales(linea.precio),
  );
}

String? avisoDeCosa(Textos textos, Caja caja, CosaPorComprar cosa) {
  final linea = cosa.linea;
  if (linea == null || !caja.encendida(Funcion.encargos)) return null;
  return switch (linea.estado) {
    EstadoDeLinea.cancelado when linea.enExistencias =>
      textos.yaEntroAExistencias,
    EstadoDeLinea.cancelado => textos.canceladoVaAExistencias,
    EstadoDeLinea.tienda => textos.yaEstaEnLaTienda,
    EstadoDeLinea.entregado => textos.yaSeEntrego,
    _ => switch (linea.cambios.lastOrNull) {
      final cambio? => textos.cambioElPrecioAlCliente(
        quetzales(cambio.antes),
        quetzales(cambio.despues),
      ),
      null => null,
    },
  };
}

/// Cuánto subió o bajó lo que costó; nulo si no cambió o no se puede saber.
String? textoDeCambio(Textos textos, CosaPorComprar cosa) {
  final cambio = cosa.revision.cambio;
  if (cambio == null || cambio == Decimal.zero) return null;
  final texto = cambio > Decimal.zero ? textos.subio : textos.bajo;
  return texto(
    quetzales(cambio.abs()),
    quetzales(cosa.precioAnterior!),
    quetzales(cosa.precio!),
  );
}

class _FilaDeCosa extends StatelessWidget {
  const _FilaDeCosa({required this.caja, required this.cosa});

  final Caja caja;
  final CosaPorComprar cosa;

  void _tocar(BuildContext context) => _intentar(
    context,
    cosa.comprada
        ? caja.compras.regresar(cosa)
        : caja.compras.comprar(
            cosa,
            cantidad: cosa.cantidad,
            proveedorId: cosa.proveedorId,
          ),
  );

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final colores = Theme.of(context).colorScheme;
    final estilos = Theme.of(context).textTheme;
    final precio = cosa.comprada ? cosa.precio : cosa.precioAnterior;
    return Column(
      children: [
        Row(
          children: [
            Semantics(
              checked: cosa.comprada,
              label: textos.marcarComprado(cosa.nombre),
              child: InkWell(
                key: ValueKey('marcar-${cosa.nombre}'),
                onTap: cosa.yaLlego ? null : () => _tocar(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: cosa.comprada ? colores.tertiary : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        width: 2,
                        color: cosa.comprada
                            ? colores.tertiary
                            : colores.onSurfaceVariant,
                      ),
                    ),
                    child: cosa.comprada
                        ? const Icon(Icons.check, color: Colors.white)
                        : null,
                  ),
                ),
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: () => abrirHoja<void>(
                  context,
                  caja,
                  _HojaDeCosa(caja: caja, cosa: cosa),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 14, 12),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              _conCantidad(cosa.cantidad, cosa.nombre),
                              style: cosa.comprada
                                  ? estilos.titleSmall?.copyWith(
                                      color: colores.onSurfaceVariant,
                                      decoration: TextDecoration.lineThrough,
                                    )
                                  : estilos.titleSmall,
                            ),
                            Text(
                              _paraQuien(textos, caja, cosa),
                              style: estilos.bodyMedium,
                            ),
                            CodigoYPrecio(
                              caja: caja,
                              cosa: cosa.conCodigos,
                              proveedorId: cosa.proveedorId,
                            ),
                            for (final aviso in [
                              ?textoDeCambio(textos, cosa),
                              ?avisoDeCosa(textos, caja, cosa),
                            ])
                              Text(
                                aviso,
                                style: estilos.bodyMedium?.copyWith(
                                  color: textoAviso,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (cosa.porSubir && caja.sinConexion)
                              Text(textos.sinSubir, style: estilos.bodyMedium),
                          ],
                        ),
                      ),
                      Text(
                        precio == null ? textos.sinPrecio : quetzales(precio),
                        style: cosa.comprada && precio != null
                            ? estilos.titleSmall
                            : estilos.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }
}

/// Dónde, cuánto y a qué precio se compra una cosa.
class _HojaDeCosa extends StatefulWidget {
  const _HojaDeCosa({required this.caja, required this.cosa});

  final Caja caja;
  final CosaPorComprar cosa;

  @override
  State<_HojaDeCosa> createState() => _HojaDeCosaState();
}

class _HojaDeCosaState extends State<_HojaDeCosa> {
  late String? _proveedorId = _cosa.proveedorId;
  late String _cantidad = '${_cosa.cantidad}';
  late String _precio = _cosa.precio?.toString() ?? '';

  CosaPorComprar get _cosa => widget.cosa;
  ComprasDeCaja get _compras => widget.caja.compras;

  void _hacer(Future<void> Function() cambio) {
    _intentar(context, cambio());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final proveedores = _compras.datos?.proveedores;
    final cuanto = leerNumero(_cantidad, decimales: 3);
    final precio = leerNumero(_precio);
    final sinPrecio = _precio.trim().isEmpty;
    final bien = cuanto != null && (sinPrecio || precio != null);
    final cambio =
        _proveedorId != _cosa.proveedorId || cuanto != _cosa.cantidad;
    final precios = [
      if (_cosa.linea?.productoId ?? _cosa.cosa.productoId
          case final productoId? when proveedores != null)
        for (final p in proveedores.deProducto(productoId))
          if (p.ultimoPrecio case final ultimo?)
            '${proveedores.proveedor(p.proveedorId).nombre} ${quetzales(ultimo)}',
    ];
    return Hoja(
      titulo: _cosa.nombre,
      pie: Column(
        spacing: 10,
        children: [
          if (!_cosa.comprada)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: bien && cambio && sinPrecio
                  ? () => _hacer(
                      () => _compras.planear(
                        _cosa,
                        cantidad: cuanto,
                        proveedorId: _proveedorId,
                      ),
                    )
                  : null,
              child: Text(textos.guardarSinMarcar),
            ),
          BotonDePie(
            texto: _cosa.comprada ? textos.guardar : textos.estadoComprado,
            alTocar: bien
                ? () => _hacer(
                    () => _compras.comprar(
                      _cosa,
                      cantidad: cuanto,
                      proveedorId: _proveedorId,
                      precio: precio,
                    ),
                  )
                : null,
          ),
        ],
      ),
      contenido: [
        Text(_paraQuien(textos, widget.caja, _cosa), style: estilos.bodyMedium),
        if (avisoDeCosa(textos, widget.caja, _cosa) case final aviso?)
          Franja(aviso),
        Text(textos.dondeLoCompra, style: estilos.titleSmall),
        if (proveedores == null || proveedores.proveedores.isEmpty)
          Text(textos.proveedoresVacio, style: estilos.bodyMedium)
        else
          Opciones(
            opciones: [
              for (final p in proveedores.proveedores) (p.id, p.nombre),
            ],
            elegida: _proveedorId,
            alElegir: (id) => setState(() => _proveedorId = id),
          ),
        CodigoEditable(
          key: ValueKey(_proveedorId),
          caja: widget.caja,
          cosa: _cosa.conCodigos,
          proveedorId: _proveedorId,
        ),
        if (precios.isNotEmpty)
          Text(
            textos.ultimosPrecios(precios.join(' · ')),
            style: estilos.bodyMedium,
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Expanded(
              child: _cosa.linea == null
                  ? Campo(
                      etiqueta: textos.cantidad,
                      inicial: _cantidad,
                      numero: true,
                      invalido: cuanto == null,
                      alCambiar: (t) => setState(() => _cantidad = t),
                    )
                  // La pidió el Cliente: no se cambia.
                  : SizedBox(
                      height: 52, // como el Campo de al lado
                      child: Center(
                        child: Dato(textos.cantidad, cantidad(_cosa.cantidad)),
                      ),
                    ),
            ),
            Expanded(
              child: Campo(
                etiqueta: textos.precioOpcional,
                inicial: _precio,
                numero: true,
                invalido: !sinPrecio && precio == null,
                alCambiar: (t) => setState(() => _precio = t),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!_cosa.yaLlego)
              OutlinedButton(
                onPressed: () => _hacer(() => _compras.noHabia(_cosa)),
                child: Text(textos.noHabia),
              ),
            if (_cosa.comprada && !_cosa.yaLlego)
              OutlinedButton(
                onPressed: () => _hacer(() => _compras.regresar(_cosa)),
                child: Text(textos.quitarDeComprado),
              ),
            if (_cosa.agregada && !_cosa.comprada)
              OutlinedButton(
                onPressed: () => _hacer(() => _compras.quitarDeLaLista(_cosa)),
                child: Text(textos.quitarDeLaLista),
              ),
          ],
        ),
      ],
    );
  }
}

/// Elegir un Producto que no está en la lista.
class _Agregar extends StatefulWidget {
  const _Agregar({required this.caja});

  final Caja caja;

  @override
  State<_Agregar> createState() => _AgregarState();
}

class _AgregarState extends State<_Agregar> {
  String _buscado = '';

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final productos = [
      for (final p in widget.caja.compras.porAgregar)
        if (widget.caja.codigos.coincide(p, _buscado)) p,
    ];
    return Hoja(
      titulo: textos.agregarParaLaTienda,
      contenido: [
        TextField(
          onChanged: (texto) => setState(() => _buscado = texto),
          decoration: InputDecoration(
            labelText: widget.caja.codigos.seVen
                ? textos.buscarProductoOCodigo
                : textos.buscarProducto,
          ),
        ),
        if (productos.isEmpty) Text(textos.productoNoEsta),
        for (final p in productos)
          Fila(
            titulo: p.nombre,
            alTocar: () {
              _intentar(context, widget.caja.compras.agregar(p.id));
              Navigator.pop(context);
            },
          ),
      ],
    );
  }
}

/// Los cambios que no subieron, con lo que se compró y su precio, aunque Compras ya esté apagada.
class ComprasRechazadas extends StatelessWidget {
  const ComprasRechazadas({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: caja,
    builder: (context, _) => Hoja(
      titulo: Textos.of(context).noSePudieronSubir,
      contenido: [
        for (final fallido in caja.compras.rechazados)
          _fallido(context, fallido),
        for (final op in caja.compras.dinero.gastosFallidos)
          _gastoFallido(context, op),
      ],
    ),
  );

  void _cerrarSiNoQuedan(BuildContext context) {
    // Mientras se reintentaba, la persona pudo cerrarla.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (caja.compras.rechazados.isEmpty &&
        caja.compras.dinero.gastosFallidos.isEmpty) {
      Navigator.pop(context);
    }
  }

  Widget _gastoFallido(BuildContext context, OperacionPendiente op) {
    final textos = Textos.of(context);
    final gasto = Gasto.deJson({...op.datos, 'id': op.id});
    return Column(
      key: ValueKey(op.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          '${textos.gastoDelViaje}: ${gasto.motivo} · ${quetzales(gasto.monto)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Franja(textoDeError(textos, Rechazo(op.rechazo!)), falla: true),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => _intentar(
                context,
                caja.cola.reintentar(op.id).whenComplete(() {
                  if (context.mounted) _cerrarSiNoQuedan(context);
                }),
              ),
              child: Text(textos.reintentar),
            ),
            TextButton(
              onPressed: () {
                caja.cola.descartar(op.id);
                _cerrarSiNoQuedan(context);
              },
              child: Text(textos.descartar),
            ),
          ],
        ),
      ],
    );
  }

  Widget _fallido(BuildContext context, CambioQueNoSubio fallido) {
    final textos = Textos.of(context);
    final cambio = fallido.cambio;
    final motivo = caja.compras.motivo(fallido);
    final que = switch (cambio.marca?.estado) {
      EstadoEnLista.comprado => textos.estadoComprado,
      EstadoEnLista.noHabia => textos.noHabia,
      EstadoEnLista.porComprar => textos.estadoPorComprar,
      null => textos.cambioEnLaLista,
    };
    return Column(
      key: ValueKey(fallido.op.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          [
            '$que: ${_conCantidad(fallido.cantidad, fallido.nombre ?? textos.productoSinBajar)}',
            if (cambio.marca?.precio case final precio?)
              textos.precioCadaUno(quetzales(precio)),
          ].join(' · '),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Franja(textoDeError(textos, Rechazo(motivo)), falla: true),
        if (motivo == 'otro_precio_mas_nuevo')
          if (caja.compras.cosas
                  .where((c) => c.cosa == cambio.cosa)
                  .firstOrNull
                  ?.precio
              case final quedo?)
            Text(textos.quedoEn(quetzales(quedo))),
        Wrap(
          spacing: 8,
          children: [
            if (caja.compras.sePuedeReintentar(fallido))
              OutlinedButton(
                onPressed: () {
                  final hecho = caja.compras.reintentar(fallido);
                  _intentar(
                    context,
                    hecho.whenComplete(() {
                      if (context.mounted) _cerrarSiNoQuedan(context);
                    }),
                  );
                },
                child: Text(switch (motivo) {
                  'cambio_mas_nuevo' || 'viaje_cerrado' => textos.marcarDeNuevo,
                  'otro_precio_mas_nuevo' => textos.usarMiPrecio,
                  _ => textos.reintentar,
                }),
              ),
            TextButton(
              onPressed: () {
                caja.cola.descartar(fallido.op.id);
                _cerrarSiNoQuedan(context);
              },
              child: Text(textos.descartar),
            ),
          ],
        ),
      ],
    );
  }
}

/// Cuánto hay de un Producto y desde cuánto aparece en la Lista de compras. Pide conexión.
class MinimoDelProducto extends StatefulWidget {
  const MinimoDelProducto({
    super.key,
    required this.caja,
    required this.productoId,
  });

  final Caja caja;
  final String productoId;

  @override
  State<MinimoDelProducto> createState() => _MinimoDelProductoState();
}

class _MinimoDelProductoState extends State<MinimoDelProducto> {
  Decimal? get _actual => widget.caja.compras.datos?.minimos[widget.productoId];

  late String _escrito = _actual?.toString() ?? '';
  bool _guardando = false;

  Future<void> _guardar(Decimal? minimo) async {
    setState(() => _guardando = true);
    try {
      await widget.caja.compras.ponerMinimo(widget.productoId, minimo);
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = widget.caja.compras.datos;
    if (datos == null) return const SizedBox.shrink();
    final textos = Textos.of(context);
    final vacio = _escrito.trim().isEmpty;
    final minimo = leerNumero(_escrito, decimales: 3, cero: true);
    final bien = vacio || minimo != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          textos.existenciasActuales(
            cantidad(datos.existencias[widget.productoId] ?? Decimal.zero),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Expanded(
              child: Campo(
                etiqueta: textos.minimoOpcional,
                inicial: _escrito,
                numero: true,
                invalido: !bien,
                alCambiar: (t) => setState(() => _escrito = t),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
              onPressed: bien && !_guardando && minimo != _actual
                  ? () => _guardar(minimo)
                  : null,
              child: Text(textos.guardarMinimo),
            ),
          ],
        ),
        Text(textos.minimoAyuda, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}
