import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/anticipo.dart';
import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../caja/entregas.dart';
import '../caja/id.dart';
import '../caja/venta.dart';
import '../documentos.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'anticipos.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';
import 'turno.dart';

/// Sin Turno abierto pide primero el Fondo inicial y sigue. Al entregar muestra el Ticket.
Future<void> entregarEncargo(
  BuildContext context,
  Caja caja,
  String encargoId,
) async {
  if (!await pedirTurno(context, caja) || !context.mounted) return;
  final venta = await abrirHoja<Venta>(
    context,
    caja,
    _Entregar(caja: caja, encargoId: encargoId),
  );
  final encargo = _encargo(caja, encargoId);
  if (venta == null || encargo == null || !context.mounted) return;
  await verTicket(context, caja, encargo, venta);
}

Encargo? _encargo(Caja caja, String id) =>
    caja.encargos.lista.where((e) => e.id == id).firstOrNull;

Future<void> verTicket(
  BuildContext context,
  Caja caja,
  Encargo encargo,
  Venta venta,
) => abrirHoja<void>(
  context,
  caja,
  HojaDeDocumento(
    caja: caja,
    documento: documentoDeVenta(
      Textos.of(context),
      negocio: caja.configuracion?.negocio ?? '',
      cliente: nombreDelCliente(caja, encargo),
      venta: venta,
    ),
    fotos: [for (final p in venta.pagos) ?p.fotoId],
  ),
);

/// Lo que se escribe para pagar una parte con una forma.
class _Parte {
  final monto = TextEditingController();
  final referencia = TextEditingController();
  Uint8List? _foto;
  String fotoId = nuevoId();

  Uint8List? get foto => _foto;

  /// Otra foto lleva otro id: la anterior quizá ya subió.
  set foto(Uint8List? foto) {
    _foto = foto;
    fotoId = nuevoId();
  }

  void dispose() {
    monto.dispose();
    referencia.dispose();
  }
}

class _Entregar extends StatefulWidget {
  const _Entregar({required this.caja, required this.encargoId});

  final Caja caja;
  final String encargoId;

  @override
  State<_Entregar> createState() => _EntregarState();
}

class _EntregarState extends State<_Entregar> {
  /// Lo que no se lleva; lo demás que está en la tienda va marcado.
  final _seQuedan = <String>{};
  final _partes = {
    for (final f in FormaDePago.values)
      if (f != FormaDePago.anticipo) f: _Parte(),
  };
  final _recibido = TextEditingController();
  FormaDePago _forma = FormaDePago.efectivo;
  bool _dividido = false;

  /// Nulo: se devuelve después.
  MetodoDePago? _devolver = MetodoDePago.efectivo;
  bool _guardando = false;
  String? _error;

  Caja get _caja => widget.caja;

  @override
  void dispose() {
    for (final p in _partes.values) {
      p.dispose();
    }
    _recibido.dispose();
    super.dispose();
  }

  Future<void> _guardar(Set<String> lineas, List<Pago> pagos) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final venta = await _caja.entregas.entregar(
        widget.encargoId,
        lineas: lineas,
        pagos: pagos,
        fotos: {for (final p in pagos) ?p.fotoId: ?_partes[p.forma]?.foto},
        devolver: _devolver,
      );
      if (mounted) Navigator.pop(context, venta);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = textoDeError(Textos.of(context), error);
      });
      // Quizá cambió el precio, otra Caja usó el Anticipo o ahora se pide Comprobante: trae las cifras de hoy.
      if (error is Rechazo) _caja.sincronizar().ignore();
    }
  }

  /// Las formas que se usan y cuánto se paga con cada una; nulo si lo escrito no es un número.
  Map<FormaDePago, Decimal?> _montos(Decimal aCobrar, List<FormaDePago> hay) =>
      aCobrar == Decimal.zero
      ? {}
      : !_dividido
      ? {_forma: aCobrar}
      : {
          for (final f in hay)
            if (_partes[f]!.monto.text.trim() case final texto
                when texto.isNotEmpty)
              f: leerNumero(texto),
        };

  bool _pideComprobante(FormaDePago forma) =>
      _caja.configuracion?.conComprobante.contains(forma.metodo) ?? false;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _caja, builder: (context, _) => _hoja());

  Widget _hoja() {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final encargo = _encargo(_caja, widget.encargoId);
    if (encargo == null) return const SizedBox();
    final enLaTienda = encargo.enLaTienda;
    final lineas = {
      for (final l in enLaTienda)
        if (!_seQuedan.contains(l.id)) l.id,
    };
    final cuenta = encargo.cuentaDe(lineas);
    final cliente = _caja.encargos.cliente(encargo.clienteId);

    final formas = [
      for (final f in _partes.keys)
        if (f != FormaDePago.fiado || (cliente?.puedeFiar ?? false)) f,
    ];
    final montos = _montos(cuenta.aCobrar, formas);
    final repartido = montos.values.nonNulls.fold(
      Decimal.zero,
      (s, m) => s + m,
    );
    final enEfectivo = montos[FormaDePago.efectivo];
    final recibido = enEfectivo == null ? null : leerNumero(_recibido.text);
    final recibidoBien =
        enEfectivo == null ||
        _recibido.text.trim().isEmpty ||
        (recibido != null && recibido >= enEfectivo);
    final fiado = montos[FormaDePago.fiado];
    final bloqueado =
        fiado != null &&
        _caja.entregas.revisarFiado(cliente!, fiado) == AvisoDeFiado.bloqueado;
    final bien =
        lineas.isNotEmpty &&
        montos.keys.every(formas.contains) &&
        !montos.containsValue(null) &&
        repartido == cuenta.aCobrar &&
        recibidoBien &&
        !bloqueado &&
        montos.keys
            .where(_pideComprobante)
            .every(
              (f) =>
                  _partes[f]!.foto != null ||
                  _partes[f]!.referencia.text.trim().isNotEmpty,
            );

    return Hoja(
      titulo: textos.entregar,
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: cuenta.aCobrar > Decimal.zero
            ? textos.cobrarYEntregar
            : textos.entregar,
        alTocar: bien && !_guardando
            ? () => _guardar(lineas, [
                for (final MapEntry(key: f, value: monto) in montos.entries)
                  Pago(
                    forma: f,
                    monto: monto!,
                    recibido: f == FormaDePago.efectivo ? recibido : null,
                    referencia: !_pideComprobante(f)
                        ? null
                        : _siHay(_partes[f]!.referencia.text),
                    fotoId: _pideComprobante(f) && _partes[f]!.foto != null
                        ? _partes[f]!.fotoId
                        : null,
                  ),
              ])
            : null,
      ),
      contenido: [
        Bloqueable(
          bloqueado: _guardando,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              for (final l in enLaTienda)
                CheckboxListTile(
                  key: ValueKey('entrega-${l.id}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: lineas.contains(l.id),
                  onChanged: (si) => setState(
                    () => si! ? _seQuedan.remove(l.id) : _seQuedan.add(l.id),
                  ),
                  title: Text(
                    '${cantidad(l.cantidad)} × ${l.descripcion}',
                    style: estilos.bodyLarge,
                  ),
                  secondary: Text(
                    quetzales(l.total),
                    style: estilos.titleSmall,
                  ),
                ),
              if (cuenta.quedan.isNotEmpty)
                Text(
                  textos.quedaAbierto(cosas(cuenta.quedan)),
                  style: estilos.bodyMedium,
                ),
              const Divider(),
              Dato(textos.totalQueSeLleva, quetzales(cuenta.total)),
              if (cuenta.anticipo > Decimal.zero)
                Dato(textos.anticipoQueSeUsa, quetzales(cuenta.anticipo)),
              Dato(textos.aCobrar, quetzales(cuenta.aCobrar), grande: true),
              if (cuenta.sobra > Decimal.zero) ..._devolucion(textos, cuenta),
              if (cuenta.aCobrar > Decimal.zero) ...[
                Text(textos.comoPaga, style: estilos.titleSmall),
                if (!_dividido)
                  Opciones(
                    opciones: [
                      for (final f in formas) (f, nombreDeForma(textos, f)),
                    ],
                    elegida: _forma,
                    alElegir: (f) => setState(() => _forma = f),
                  )
                else ...[
                  for (final f in formas)
                    _numero(
                      nombreDeForma(textos, f),
                      _partes[f]!.monto,
                      error: montos.containsKey(f) && montos[f] == null
                          ? textos.numeroInvalido
                          : null,
                    ),
                  Dato(
                    repartido > cuenta.aCobrar
                        ? textos.pasaDeLoQueSeCobra
                        : textos.faltaRepartir,
                    quetzales((cuenta.aCobrar - repartido).abs()),
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _dividido = !_dividido),
                    child: Text(
                      _dividido ? textos.unSoloMetodo : textos.dividirPago,
                    ),
                  ),
                ),
                if (enEfectivo != null) ...[
                  _numero(
                    textos.recibidoEnEfectivo,
                    _recibido,
                    error: recibidoBien
                        ? null
                        : recibido == null
                        ? textos.numeroInvalido
                        : textos.recibidoNoAlcanza,
                  ),
                  if (recibido != null && recibidoBien)
                    Dato(
                      textos.vuelto,
                      quetzales(recibido - enEfectivo),
                      grande: true,
                    ),
                ],
                if (fiado != null) ..._fiado(textos, cliente!, fiado),
                for (final f in montos.keys.where(_pideComprobante)) ...[
                  Text(
                    textos.comprobanteDe(nombreDeForma(textos, f)),
                    style: estilos.titleSmall,
                  ),
                  ComprobanteDePago(
                    key: ValueKey('comprobante-de-${f.name}'),
                    referencia: _partes[f]!.referencia,
                    foto: _partes[f]!.foto,
                    alEscribir: () => setState(() {}),
                    alCambiarFoto: (foto) =>
                        setState(() => _partes[f]!.foto = foto),
                    alFallar: (error) =>
                        setState(() => _error = textoDeError(textos, error)),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  static String? _siHay(String texto) =>
      texto.trim().isEmpty ? null : texto.trim();

  Widget _numero(String nombre, TextEditingController donde, {String? error}) =>
      TextField(
        controller: donde,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: nombre,
          hintText: 'Q',
          errorText: error,
        ),
      );

  List<Widget> _devolucion(Textos textos, CuentaDeEntrega cuenta) => [
    Franja(textos.sobranDelAnticipo(quetzales(cuenta.sobra))),
    Text(textos.comoLoDevuelve, style: Theme.of(context).textTheme.titleSmall),
    Opciones<MetodoDePago?>(
      opciones: [
        for (final m in MetodoDePago.deDinero) (m, nombreDelMetodo(textos, m)),
        (null, textos.despues),
      ],
      elegida: _devolver,
      alElegir: (m) => setState(() => _devolver = m),
    ),
  ];

  List<Widget> _fiado(Textos textos, Cliente cliente, Decimal monto) {
    final aviso = _caja.entregas.revisarFiado(cliente, monto);
    return [
      Dato(switch (cliente.saldoEn) {
        final en? when _caja.sinConexion => textos.saldoAl(fechaHora(en)),
        _ => textos.saldo,
      }, quetzales(cliente.saldo)),
      Dato(textos.saldoNuevo, quetzales(cliente.saldo + monto)),
      if (aviso != AvisoDeFiado.ninguno)
        Franja(
          aviso == AvisoDeFiado.avisa
              ? textos.pasaDelLimite(quetzales(cliente.limite!))
              : textos.errorSobreElLimite,
          falla: aviso == AvisoDeFiado.bloqueado,
        ),
    ];
  }
}

/// Lo que sobró en un Encargo que ya se cerró.
Future<void> devolverLoQueSobra(
  BuildContext context,
  Caja caja,
  String encargoId,
) async {
  if (!await pedirTurno(context, caja) || !context.mounted) return;
  await abrirHoja<void>(
    context,
    caja,
    _Devolver(caja: caja, encargoId: encargoId),
  );
}

class _Devolver extends StatefulWidget {
  const _Devolver({required this.caja, required this.encargoId});

  final Caja caja;
  final String encargoId;

  @override
  State<_Devolver> createState() => _DevolverState();
}

class _DevolverState extends State<_Devolver> {
  MetodoDePago _metodo = MetodoDePago.efectivo;
  bool _guardando = false;
  String? _error;

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.caja.entregas.devolver(widget.encargoId, _metodo);
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = textoDeError(Textos.of(context), error);
      });
      if (error is Rechazo) widget.caja.sincronizar().ignore();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.caja,
    builder: (context, _) {
      final textos = Textos.of(context);
      final sobra =
          _encargo(widget.caja, widget.encargoId)?.sobra ?? Decimal.zero;
      return Hoja(
        titulo: textos.devolver,
        error: _error,
        ocupada: _guardando,
        pie: BotonDePie(
          texto: textos.devolverMonto(quetzales(sobra)),
          alTocar: sobra > Decimal.zero && !_guardando ? _guardar : null,
        ),
        contenido: [
          Dato(textos.sobra, quetzales(sobra), grande: true),
          Text(
            textos.comoLoDevuelve,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          Bloqueable(
            bloqueado: _guardando,
            child: Opciones(
              opciones: [
                for (final m in MetodoDePago.deDinero)
                  (m, nombreDelMetodo(textos, m)),
              ],
              elegida: _metodo,
              alElegir: (m) => setState(() => _metodo = m),
            ),
          ),
        ],
      );
    },
  );
}

/// En el inicio: Encargos entregados con dinero por devolver, o que dos Cajas pagaron con el mismo Anticipo.
class EncargosPorResolver extends StatelessWidget {
  const EncargosPorResolver({
    super.key,
    required this.caja,
    required this.alAbrir,
  });

  final Caja caja;

  /// Nulo con Encargos apagada: se ve, pero no hay dónde abrirlo.
  final ValueChanged<String>? alAbrir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final suyos = caja.encargos.porResolver;
    if (suyos.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 24, 14, 8),
          child: Text(
            textos.dineroPorResolver,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final e in suyos)
          Fila(
            titulo: nombreDelCliente(caja, e),
            detalle: e.dejado > Decimal.zero
                ? textos.hayQueDevolver(quetzales(e.dejado))
                : textos.hayQueCobrar(quetzales(-e.dejado)),
            alTocar: alAbrir == null ? null : () => alAbrir!(e.id),
          ),
      ],
    );
  }
}
