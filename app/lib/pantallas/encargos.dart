import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../formato.dart';
import '../tema.dart';
import '../textos/textos.dart';
import 'anticipos.dart';
import 'con_panel.dart';
import 'entregar.dart';
import 'errores.dart';
import 'fiado.dart';
import 'foto.dart';
import 'hoja.dart';
import 'llegada.dart';
import 'mensaje.dart';
import 'nuevo_encargo.dart';
import 'piezas.dart';

enum _Filtro { abiertos, paraEntregar, cerrados }

class Encargos extends StatefulWidget {
  const Encargos({super.key, required this.caja, this.elegido});

  final Caja caja;

  /// El que se abre primero, si viene de otra pantalla.
  final String? elegido;

  @override
  State<Encargos> createState() => _EncargosState();
}

class _EncargosState extends State<Encargos> {
  final _buscado = TextEditingController();
  _Filtro _filtro = _Filtro.abiertos;
  late String? _elegido = widget.elegido;

  Caja get _caja => widget.caja;

  @override
  void dispose() {
    _buscado.dispose();
    super.dispose();
  }

  Future<void> _nuevo() async {
    final id = await nuevoEncargo(context, _caja);
    if (id == null || !mounted) return;
    setState(() {
      _elegido = id;
      _filtro = _Filtro.abiertos;
      _buscado.clear();
    });
  }

  bool _pasa(Encargo e) => switch (_filtro) {
    _Filtro.abiertos => e.abierto,
    _Filtro.paraEntregar => e.enLaTienda.isNotEmpty,
    _Filtro.cerrados => !e.abierto,
  };

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final buscado = paraBuscar(_buscado.text);
    final todos = _caja.encargos.lista;
    final elegido = todos.where((e) => e.id == _elegido).firstOrNull;
    final visibles = [
      for (final e in todos)
        if (_pasa(e) &&
            paraBuscar('${nombreDelCliente(_caja, e)} ${cosas(e.lineas)}')
                .contains(buscado))
          e,
    ];
    return PantallaConPanel(
      panelAbierto: elegido != null,
      alVolver: () => setState(() => _elegido = null),
      panel: elegido == null
          ? Vacio(textos.encargosPanelVacio)
          : _Detalle(key: ValueKey(elegido.id), caja: _caja, encargo: elegido),
      contenido: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    controller: _buscado,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(hintText: textos.buscarEncargo),
                  ),
                ),
                FilledButton(
                  onPressed: _nuevo,
                  child: Text(textos.nuevoEncargo),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Opciones(
              opciones: [
                (_Filtro.abiertos, textos.filtroAbiertos),
                (_Filtro.paraEntregar, textos.filtroParaEntregar),
                (_Filtro.cerrados, textos.filtroCerrados),
              ],
              elegida: _filtro,
              alElegir: (filtro) => setState(() => _filtro = filtro),
            ),
          ),
          const Divider(),
          Expanded(
            child: visibles.isEmpty
                ? Vacio(textos.encargosVacio)
                : ListView(
                    children: [for (final e in visibles) _fila(textos, e)],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _fila(Textos textos, Encargo encargo) => Fila(
    titulo: nombreDelCliente(_caja, encargo),
    detalle: cosas(encargo.lineas),
    elegida: encargo.id == _elegido,
    alTocar: () => setState(() => _elegido = encargo.id),
    derecha: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 4,
      children: [
        _EtiquetaDeEncargo(caja: _caja, encargo: encargo),
        Text(
          encargo.abierto
              ? loQueFalta(textos, encargo)
              : fecha(encargo.anotadoEn),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );
}

String nombreDelCliente(Caja caja, Encargo encargo) =>
    caja.encargos.cliente(encargo.clienteId)?.nombre ??
    '—'; // rechazado porque ese Cliente no existe

String cosas(Iterable<LineaDeEncargo> lineas) => [
  for (final l in lineas)
    '${l.cantidad == Decimal.one ? '' : '${cantidad(l.cantidad)} × '}${l.descripcion}',
].join(', ');

enum _Tono { aviso, bien, neutro, falla }

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, this.tono);

  final String texto;
  final _Tono tono;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    final (fondo, letra) = switch (tono) {
      _Tono.aviso => (fondoAviso, textoAviso),
      _Tono.bien => (fondoBien, colores.tertiary),
      _Tono.neutro => (const Color(0xffe9ecf1), colores.onSurfaceVariant),
      _Tono.falla => (fondoError, colores.error),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        child: Text(
          texto,
          style: TextStyle(
            color: letra,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _EtiquetaDeEncargo extends StatelessWidget {
  const _EtiquetaDeEncargo({required this.caja, required this.encargo});

  final Caja caja;
  final Encargo encargo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    if (encargo.porSubir case final op?) {
      return op.rechazo == null
          ? _Etiqueta(textos.sinSubir, _Tono.neutro)
          : _Etiqueta(textos.noSeSubio, _Tono.falla);
    }
    return switch (encargo.estado) {
      EstadoDeEncargo.porComprar => _porComprar(textos, caja),
      EstadoDeEncargo.enCamino => _Etiqueta(
        textos.estadoEnCamino,
        _Tono.neutro,
      ),
      EstadoDeEncargo.llegoUnaParte => _Etiqueta(
        textos.estadoLlegoUnaParte,
        _Tono.bien,
      ),
      EstadoDeEncargo.listo => _Etiqueta(textos.estadoListo, _Tono.bien),
      EstadoDeEncargo.entregado => _Etiqueta(
        textos.estadoEntregado,
        _Tono.neutro,
      ),
      EstadoDeEncargo.cancelado => _Etiqueta(
        textos.estadoCancelado,
        _Tono.neutro,
      ),
    };
  }
}

/// Sin Compras no hay Lista de compras donde buscarlo.
_Etiqueta _porComprar(Textos textos, Caja caja) => _Etiqueta(
  caja.encendida(Funcion.compras)
      ? textos.estadoPorComprar
      : textos.estadoPendiente,
  _Tono.aviso,
);

class _Detalle extends StatelessWidget {
  const _Detalle({super.key, required this.caja, required this.encargo});

  final Caja caja;
  final Encargo encargo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final cliente = caja.encargos.cliente(encargo.clienteId);
    final telefono = cliente?.telefono;
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombreDelCliente(caja, encargo),
                        style: estilos.titleMedium,
                      ),
                      Text(
                        [fecha(encargo.anotadoEn), ?telefono].join(' · '),
                        style: estilos.bodyMedium,
                      ),
                    ],
                  ),
                ),
                _EtiquetaDeEncargo(caja: caja, encargo: encargo),
              ],
            ),
          ),
          if (encargo.porSubir case final op?)
            op.rechazo == null
                ? Franja(textos.sinSubirAyuda)
                : _Rechazado(caja: caja, encargo: encargo),
          const Divider(),
          for (final linea in encargo.lineas) ...[
            _linea(context, textos, linea),
            const Divider(),
          ],
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (encargo.nota case final nota?)
                  Text(nota, style: estilos.bodyLarge),
                CuentaDeEncargo(caja: caja, encargo: encargo),
                if (encargo.enLaTienda.isNotEmpty) ...[
                  OutlinedButton(
                    onPressed: () => avisarQueLlego(context, caja, encargo),
                    child: Text(textos.avisarQueLlego),
                  ),
                  BotonDePie(
                    texto: textos.entregarYCobrar,
                    alTocar: () => entregarEncargo(context, caja, encargo.id),
                  ),
                ],
                if (caja.usuario!.esDueno && cliente != null)
                  TextButton(
                    onPressed: () => abrirHoja<void>(
                      context,
                      caja,
                      FiadoDelCliente(caja: caja, cliente: cliente),
                    ),
                    child: Text(textos.fiadoDelCliente),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linea(BuildContext context, Textos textos, LineaDeEncargo linea) {
    final estilos = Theme.of(context).textTheme;
    final sePuedeCambiar =
        caja.usuario!.esDueno &&
        linea.estado.abierta &&
        encargo.porSubir == null;
    // Con Compras encendida llega junto, con el Viaje.
    final puedeLlegar =
        !caja.encendida(Funcion.compras) &&
        encargo.porSubir == null &&
        linea.estado.abierta &&
        linea.estado != EstadoDeLinea.tienda;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: Text(
                  '${cantidad(linea.cantidad)} × ${linea.descripcion}',
                  style: estilos.bodyLarge,
                ),
              ),
              Text(quetzales(linea.total), style: estilos.titleSmall),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                switch (linea.estado) {
                  EstadoDeLinea.pendiente => _porComprar(textos, caja),
                  EstadoDeLinea.comprado => _Etiqueta(
                    textos.estadoComprado,
                    _Tono.neutro,
                  ),
                  EstadoDeLinea.tienda => _Etiqueta(
                    textos.estadoEnLaTienda,
                    _Tono.bien,
                  ),
                  EstadoDeLinea.entregado => _Etiqueta(
                    textos.estadoEntregado,
                    _Tono.neutro,
                  ),
                  EstadoDeLinea.cancelado => _Etiqueta(
                    textos.estadoCancelado,
                    _Tono.neutro,
                  ),
                },
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (sePuedeCambiar)
                      OutlinedButton(
                        onPressed: () => abrirHoja<void>(
                          context,
                          caja,
                          _CambiarPrecio(
                            caja: caja,
                            encargoId: encargo.id,
                            linea: linea,
                          ),
                        ),
                        child: Text(textos.cambiarPrecio),
                      ),
                    if (puedeLlegar)
                      BotonLlego(
                        caja: caja,
                        encargoId: encargo.id,
                        lineaId: linea.id,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Text(textos.precioCadaUno(quetzales(linea.precio))),
          if (linea.costoEstimado case final costo?)
            Text(textos.costoEstimadoCadaUno(quetzales(costo))),
          for (final c in linea.cambios)
            Text(
              textos.cambioDePrecio(
                quetzales(c.antes),
                quetzales(c.despues),
                c.usuario,
                fechaHora(c.en),
              ),
              style: estilos.bodyMedium,
            ),
          if (linea.enlace case final enlace?)
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _abrir(context, enlace),
              icon: const Icon(Icons.link),
              label: Text(enlace, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (linea.fotoId case final foto?) FotoDeLinea(caja: caja, id: foto),
        ],
      ),
    );
  }

  Future<void> _abrir(BuildContext context, String enlace) async {
    final avisos = ScaffoldMessenger.of(context);
    final textos = Textos.of(context);
    if (!enlaceValido(enlace) || !await abrirFuera(Uri.parse(enlace))) {
      avisos.showSnackBar(SnackBar(content: Text(textos.noSeAbrioEnlace)));
    }
  }
}

/// Por qué el servidor no aceptó un Encargo y qué se puede hacer.
class _Rechazado extends StatelessWidget {
  const _Rechazado({required this.caja, required this.encargo});

  final Caja caja;
  final Encargo encargo;

  Future<void> _descartar(BuildContext context) async {
    final textos = Textos.of(context);
    final si = await abrirHoja<bool>(
      context,
      caja,
      Builder(
        builder: (context) => Hoja(
          titulo: textos.descartarPregunta,
          contenido: [
            Text(
              textos.descartarAyuda,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
          pie: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(textos.descartar),
          ),
        ),
      ),
    );
    if (si ?? false) caja.cola.descartar(encargo.id);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final op = encargo.porSubir!;
    final usuario = caja.usuario!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Franja(textoDeError(textos, Rechazo(op.rechazo!)), falla: true),
        if (caja.cola.laEsperan(op.id)) Franja(textos.encargoConAnticipo),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => caja.cola.reintentar(encargo.id),
                child: Text(textos.reintentar),
              ),
              if ((usuario.esDueno || usuario == op.usuario) &&
                  !caja.cola.laEsperan(op.id))
                TextButton(
                  onPressed: () => _descartar(context),
                  child: Text(textos.descartar),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Los que no se pudieron subir; se ve aunque Encargos ya esté apagada, para que no se pierda ninguno.
class EncargosRechazados extends StatelessWidget {
  const EncargosRechazados({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: caja,
    builder: (context, _) => Hoja(
      titulo: Textos.of(context).noSePudieronSubir,
      contenido: [
        if (caja.usuario != null)
          for (final e in caja.encargos.rechazados) ...[
            Text(
              '${nombreDelCliente(caja, e)}: ${cosas(e.lineas)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            _Rechazado(caja: caja, encargo: e),
          ],
      ],
    ),
  );
}

/// Solo el Dueño. Pide conexión.
class _CambiarPrecio extends StatefulWidget {
  const _CambiarPrecio({
    required this.caja,
    required this.encargoId,
    required this.linea,
  });

  final Caja caja;
  final String encargoId;
  final LineaDeEncargo linea;

  @override
  State<_CambiarPrecio> createState() => _CambiarPrecioState();
}

class _CambiarPrecioState extends State<_CambiarPrecio> {
  final _precio = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _precio.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.caja.encargos.cambiarPrecio(
        widget.encargoId,
        widget.linea.id,
        leerNumero(_precio.text)!,
      );
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = textoDeError(Textos.of(context), error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final precio = leerNumero(_precio.text);
    final bien = precio != null;
    final porcentaje = widget.caja.encargos.porcentaje;
    final costo = widget.linea.costoEstimado;
    return Hoja(
      titulo: textos.cambiarPrecio,
      error: _error,
      pie: BotonDePie(
        texto: textos.guardarPrecio,
        alTocar: bien && !_guardando ? _guardar : null,
      ),
      contenido: [
        Text(
          widget.linea.descripcion,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(textos.precioActual(quetzales(widget.linea.precio))),
        TextField(
          controller: _precio,
          autofocus: true,
          enabled: !_guardando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: textos.precioAlCliente,
            hintText: 'Q',
            errorText: _precio.text.trim().isEmpty || bien
                ? null
                : textos.numeroInvalido,
            helperText: costo == null || porcentaje == null
                ? null
                : textos.sugerido(
                    quetzales(precioSugerido(costo, porcentaje)),
                    '$porcentaje',
                  ),
          ),
        ),
      ],
    );
  }
}
