import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../caja/lista_de_compras.dart';
import '../caja/revision_de_precios.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'cambiar_precio.dart';
import 'codigo_del_proveedor.dart';
import 'confirmar_precio.dart';
import 'con_panel.dart';
import 'dinero_del_viaje.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'lista_de_compras.dart';

/// Cuántas cosas compradas no tienen precio.
int preciosQueFaltan(Iterable<CosaPorComprar> cosas) =>
    cosas.where((c) => c.comprada && c.precio == null).length;

/// Lo comprado, por Proveedor como los recibos: lo que costó, qué cambió y cuánto se gana.
class RevisionDePrecios extends StatefulWidget {
  const RevisionDePrecios({super.key, required this.caja});

  final Caja caja;

  @override
  State<RevisionDePrecios> createState() => _RevisionDePreciosState();
}

class _RevisionDePreciosState extends State<RevisionDePrecios> {
  Caja get _caja => widget.caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final cosas = _caja.compras.cosas;
    final faltan = preciosQueFaltan(cosas);
    final grupos = [
      for (final (proveedor, suyas) in _caja.compras.grupos)
        if (suyas.where((c) => c.comprada).toList() case final compradas
            when compradas.isNotEmpty)
          (proveedor, compradas),
    ];
    return PantallaConPanel(
      panel: PanelDelViaje(caja: _caja),
      contenido: ListView(
        children: [
          if (grupos.isEmpty)
            Vacio(
              _caja.compras.datos == null
                  ? textos.listaSinBajar
                  : textos.nadaPorRevisar,
            ),
          if (faltan > 0) Franja(textos.faltanPrecios(faltan)),
          for (final (proveedor, compradas) in grupos) ...[
            EncabezadoDeGrupo(proveedor?.nombre ?? textos.sinProveedor),
            for (final c in compradas)
              _Cosa(
                key: ValueKey(c.cosa),
                caja: _caja,
                cosa: c,
                proveedor: proveedor?.nombre,
                // Al volver puede haber un precio propuesto, que no avisa.
                alDecidir: () async {
                  await cambiarPrecioAlCliente(
                    context,
                    _caja,
                    c.encargo!.id,
                    c.linea!.id,
                  );
                  if (mounted) setState(() {});
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _Cosa extends StatelessWidget {
  const _Cosa({
    super.key,
    required this.caja,
    required this.cosa,
    required this.proveedor,
    required this.alDecidir,
  });

  final Caja caja;
  final CosaPorComprar cosa;
  final String? proveedor;
  final VoidCallback alDecidir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          '${cantidad(cosa.cantidad)} × ${cosa.nombre}',
                          style: estilos.titleSmall,
                        ),
                        Text(
                          cosa.delCliente
                              ? textos.para(
                                  nombreDelCliente(caja, cosa.encargo!),
                                )
                              : textos.paraLaTienda,
                          style: estilos.bodyMedium,
                        ),
                        if (cosa.codigo case final codigo?)
                          CodigoDelProveedor(codigo),
                        if (avisoDeCosa(textos, caja, cosa) case final aviso?)
                          Text(aviso, style: estilos.bodyMedium),
                        if (cosa.porSubir && caja.sinConexion)
                          Text(textos.sinSubir, style: estilos.bodyMedium),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: _Costo(caja: caja, cosa: cosa),
                  ),
                ],
              ),
              if (cosa.precio == null)
                Text(
                  [
                    textos.escribaElRecibo,
                    if (cosa.confirmado case final confirmado?)
                      '${textoDeConfirmado(textos, confirmado)}.'
                    else if (cosa.precioAnterior case final antes?)
                      textos.antesCosto(quetzales(antes)),
                  ].join(' '),
                  style: estilos.bodyMedium,
                )
              else ...[
                _cambio(textos, estilos),
                ..._ganancias(context, textos),
              ],
              ..._decision(textos, estilos),
            ],
          ),
        ),
        const Divider(),
      ],
    );
  }

  Widget _cambio(Textos textos, TextTheme estilos) {
    final contra = switch (cosa.referencia) {
      Referencia.confirmado => textos.comparadoConConfirmado(
        proveedor ?? textos.sinProveedor,
        fecha(cosa.confirmado!.en),
      ),
      Referencia.ultimoPrecio => textos.comparadoConUltimo(
        proveedor ?? textos.sinProveedor,
      ),
      Referencia.costoEstimado => textos.comparadoConEstimado,
      null => textos.sinConQueComparar,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        if (textoDeCambio(textos, cosa) case final cambio?)
          Franja(cambio)
        else if (cosa.referencia != null)
          Text(textos.costoLoMismo),
        Text(contra, style: estilos.bodyMedium),
      ],
    );
  }

  List<Widget> _ganancias(BuildContext context, Textos textos) {
    final revision = cosa.revision;
    final precio = quetzales(cosa.precioDeVenta);
    // Lo entregado ya no cambia de precio.
    final sugerido = cosa.linea?.estado == EstadoDeLinea.entregado
        ? null
        : revision.sugerido(caja.encargos.porcentaje);
    return [
      _ganancia(
        context,
        cosa.delCliente
            ? textos.precioAlClienteEs(precio)
            : textos.precioDeVentaEs(precio),
        textoDeGanancia(textos, revision.ganancia!),
        pierde: revision.ganancia! < Decimal.zero,
      ),
      if (sugerido != null)
        _ganancia(
          context,
          textos.sugeridoEs(quetzales(sugerido)),
          textoDeGanancia(
            textos,
            revision.gananciaCon(sugerido)!,
            posible: true,
          ),
        ),
    ];
  }

  Widget _ganancia(
    BuildContext context,
    String precio,
    String ganancia, {
    bool pierde = false,
  }) {
    final tema = Theme.of(context);
    return Row(
      spacing: 10,
      children: [
        Expanded(child: Text(precio)),
        Text(
          ganancia,
          style: tema.textTheme.titleSmall?.copyWith(
            color: pierde ? tema.colorScheme.error : null,
          ),
        ),
      ],
    );
  }

  List<Widget> _decision(Textos textos, TextTheme estilos) {
    final linea = cosa.linea;
    if (linea == null || !linea.estado.abierta) return const [];
    if (cosa.encargo!.porSubir != null) {
      return [Text(textos.sinSubirAyuda, style: estilos.bodyMedium)];
    }
    return [
      if (caja.encargos.propuesto(linea) case final propuesto?)
        Text(textos.precioPropuesto(quetzales(propuesto.precio))),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: alDecidir,
          child: Text(textos.cambiarPrecio),
        ),
      ),
    ];
  }
}

/// Lo que costó cada uno. Se guarda solo al terminar de escribir, al tocar otra cosa o al salir de la app.
class _Costo extends StatefulWidget {
  const _Costo({required this.caja, required this.cosa});

  final Caja caja;
  final CosaPorComprar cosa;

  @override
  State<_Costo> createState() => _CostoState();
}

class _CostoState extends State<_Costo> {
  late final _texto = TextEditingController(text: _guardado);
  final _foco = FocusNode();
  late final AppLifecycleListener _alSalir;

  /// Hay algo escrito aquí que no se ha guardado.
  bool _escrito = false;

  String get _guardado => widget.cosa.precio?.toStringAsFixed(2) ?? '';

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      if (!_foco.hasFocus) _guardar();
    });
    _alSalir = AppLifecycleListener(onInactive: _guardar, onHide: _guardar);
  }

  @override
  void didUpdateWidget(_Costo anterior) {
    super.didUpdateWidget(anterior);
    if (!_escrito && widget.cosa.precio != anterior.cosa.precio) {
      _texto.text = _guardado;
    }
  }

  @override
  void dispose() {
    _alSalir.dispose();
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final precio = leerNumero(_texto.text);
    if (!_escrito || (precio == null && _texto.text.trim().isNotEmpty)) return;
    _escrito = false;
    final cosa = widget.cosa;
    if (precio == cosa.precio) return;
    try {
      await widget.caja.compras.comprar(
        cosa,
        cantidad: cosa.cantidad,
        proveedorId: cosa.proveedorId,
        precio: precio,
      );
    } on Exception catch (error) {
      if (mounted) {
        avisarError(context, error);
        if (!_escrito) _texto.text = _guardado; // el que de verdad quedó
      }
      if (error is Rechazo) await widget.caja.sincronizar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final invalido =
        _texto.text.trim().isNotEmpty && leerNumero(_texto.text) == null;
    return TextField(
      key: ValueKey('costo-${widget.cosa.nombre}'),
      controller: _texto,
      focusNode: _foco,
      textAlign: TextAlign.end,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() => _escrito = true),
      onTapOutside: (_) => _foco.unfocus(),
      decoration: InputDecoration(
        labelText: textos.costoPagado,
        hintText: 'Q',
        errorText: invalido ? textos.numeroInvalido : null,
      ),
    );
  }
}
