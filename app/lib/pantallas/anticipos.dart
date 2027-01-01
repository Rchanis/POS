import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/anticipo.dart';
import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/cola.dart';
import '../caja/encargo.dart';
import '../documentos.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'encargos.dart';
import 'errores.dart';
import 'foto.dart';
import 'hoja.dart';
import 'piezas.dart';
import 'turno.dart';

/// "Falta Q50.00", "Pagado" o "Sobran Q50.00".
String loQueFalta(Textos textos, Encargo encargo) =>
    encargo.sobra > Decimal.zero
    ? textos.sobraMonto(quetzales(encargo.sobra))
    : encargo.falta > Decimal.zero
    ? textos.faltaMonto(quetzales(encargo.falta))
    : textos.pagado;

/// Lo que vale, lo que ha dejado el Cliente y lo que falta.
class CuentaDeEncargo extends StatelessWidget {
  const CuentaDeEncargo({super.key, required this.caja, required this.encargo});

  final Caja caja;
  final Encargo encargo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final rechazo = encargo.porSubir?.rechazo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (encargo.abierto)
          Dato(textos.totalPorEntregar, quetzales(encargo.totalPorEntregar)),
        for (final a in encargo.anticipos)
          ListTile(
            key: ValueKey(a.id),
            dense: true,
            contentPadding: EdgeInsets.zero,
            onTap: () => abrirHoja<void>(
              context,
              caja,
              _HojaDeDocumento(caja: caja, encargo: encargo, anticipo: a),
            ),
            title: Text(
              textos.anticipoNumero(a.numero),
              style: estilos.bodyLarge,
            ),
            subtitle: Text(
              [
                fecha(a.recibidoEn),
                nombreDelMetodo(textos, a.metodo),
                if (a.porSubir case final op?)
                  op.rechazo == null ? textos.sinSubir : textos.noSeSubio,
              ].join(' · '),
              style: estilos.bodyMedium,
            ),
            trailing: Text(quetzales(a.monto), style: estilos.bodyLarge),
          ),
        if (encargo.sobra > Decimal.zero)
          Franja(textos.sobraAyuda(quetzales(encargo.sobra))),
        if (encargo.abierto) ...[
          Dato(textos.falta, quetzales(encargo.falta), grande: true),
          Text(textos.precioPuedeCambiar, style: estilos.bodyMedium),
          if (encargo.falta > Decimal.zero &&
              (rechazo == null || rechazo == fallaDelServidor))
            OutlinedButton(
              onPressed: () => recibirAnticipo(context, caja, encargo.id),
              child: Text(textos.recibirAnticipo),
            ),
        ],
      ],
    );
  }
}

/// Sin Turno abierto pide primero el Fondo inicial y sigue. Al guardar muestra el documento.
Future<void> recibirAnticipo(
  BuildContext context,
  Caja caja,
  String encargoId,
) async {
  if (caja.turnos.registrada == null) {
    avisar(context, Textos.of(context).noEsCaja);
    return;
  }
  if (caja.turnos.abierto == null) {
    final abierto = await abrirHoja<bool>(
      context,
      caja,
      AbrirTurno(caja: caja),
    );
    if (abierto != true || !context.mounted) return;
  }
  final anticipo = await abrirHoja<Anticipo>(
    context,
    caja,
    _RecibirAnticipo(caja: caja, encargoId: encargoId),
  );
  if (anticipo == null || !context.mounted) return;
  final encargo = caja.encargos.lista
      .where((e) => e.id == encargoId)
      .firstOrNull;
  if (encargo == null) return;
  await abrirHoja<void>(
    context,
    caja,
    _HojaDeDocumento(caja: caja, encargo: encargo, anticipo: anticipo),
  );
}

class _RecibirAnticipo extends StatefulWidget {
  const _RecibirAnticipo({required this.caja, required this.encargoId});

  final Caja caja;
  final String encargoId;

  @override
  State<_RecibirAnticipo> createState() => _RecibirAnticipoState();
}

class _RecibirAnticipoState extends State<_RecibirAnticipo> {
  final _monto = TextEditingController();
  final _referencia = TextEditingController();
  MetodoDePago _metodo = MetodoDePago.efectivo;
  Uint8List? _foto;
  bool _guardando = false;
  String? _error;

  Caja get _caja => widget.caja;

  @override
  void dispose() {
    _monto.dispose();
    _referencia.dispose();
    super.dispose();
  }

  Future<void> _guardar(bool conComprobante) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    final referencia = _referencia.text.trim();
    try {
      final anticipo = await _caja.turnos.recibir(
        widget.encargoId,
        monto: leerNumero(_monto.text)!,
        metodo: _metodo,
        referencia: conComprobante && referencia.isNotEmpty ? referencia : null,
        foto: conComprobante ? _foto : null,
      );
      if (mounted) Navigator.pop(context, anticipo);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = textoDeError(Textos.of(context), error);
      });
      // Quizá cambió el precio, otra Caja recibió algo o ahora se pide Comprobante.
      if (error is Rechazo) _caja.sincronizar().ignore();
    }
  }

  Future<void> _tomarFoto(ImageSource origen) async {
    try {
      final foto = await pedirFoto(origen);
      if (foto == null) return;
      revisarFoto(foto);
      if (mounted) setState(() => _foto = foto);
    } on Exception catch (error) {
      if (mounted) {
        setState(() => _error = textoDeError(Textos.of(context), error));
      }
    }
  }

  void _poner(Decimal monto) => setState(() => _monto.text = '$monto');

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _caja, builder: (context, _) => _hoja());

  Widget _hoja() {
    final textos = Textos.of(context);
    final falta =
        _caja.encargos.lista
            .where((e) => e.id == widget.encargoId)
            .firstOrNull
            ?.falta ??
        Decimal.zero;
    final monto = leerNumero(_monto.text);
    final deMas = monto != null && monto > falta;
    final conComprobante =
        _caja.configuracion?.conComprobante.contains(_metodo) ?? false;
    final bien =
        monto != null &&
        !deMas &&
        (!conComprobante ||
            _foto != null ||
            _referencia.text.trim().isNotEmpty);
    return Hoja(
      titulo: textos.recibirAnticipo,
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: textos.guardarAnticipo,
        alTocar: bien && !_guardando ? () => _guardar(conComprobante) : null,
      ),
      contenido: [
        Bloqueable(
          bloqueado: _guardando,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Dato(textos.falta, quetzales(falta)),
              TextField(
                controller: _monto,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: textos.monto,
                  hintText: '0',
                  errorText: deMas
                      ? textos.errorAnticipoDeMas
                      : _monto.text.trim().isEmpty || monto != null
                      ? null
                      : textos.numeroInvalido,
                ),
              ),
              Opciones(
                opciones: [
                  (mitad(falta), textos.cincuentaPorCiento),
                  (falta, textos.todo),
                ],
                alElegir: _poner,
              ),
              Text(
                textos.comoPaga,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Opciones(
                opciones: [
                  for (final m in MetodoDePago.values)
                    (m, nombreDelMetodo(textos, m)),
                ],
                elegida: _metodo,
                alElegir: (m) => setState(() => _metodo = m),
              ),
              if (conComprobante) ..._comprobante(textos),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _comprobante(Textos textos) => [
    Text(
      textos.comprobanteDePago,
      style: Theme.of(context).textTheme.titleSmall,
    ),
    TextField(
      controller: _referencia,
      maxLength: 100,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: textos.referencia,
        helperText: textos.comprobanteAyuda,
        counterText: '',
      ),
    ),
    if (_foto case final foto?) FotoEnPantalla(foto),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_foto != null)
          OutlinedButton(
            onPressed: () => setState(() => _foto = null),
            child: Text(textos.quitarFoto),
          )
        else ...[
          if (hayCamara)
            OutlinedButton.icon(
              onPressed: () => _tomarFoto(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(textos.tomarFoto),
            ),
          OutlinedButton.icon(
            onPressed: () => _tomarFoto(ImageSource.gallery),
            icon: const Icon(Icons.image_outlined),
            label: Text(textos.elegirFoto),
          ),
        ],
      ],
    ),
  ];
}

class _HojaDeDocumento extends StatelessWidget {
  const _HojaDeDocumento({
    required this.caja,
    required this.encargo,
    required this.anticipo,
  });

  final Caja caja;
  final Encargo encargo;
  final Anticipo anticipo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final documento = documentoDeAnticipo(
      textos,
      negocio: caja.configuracion?.negocio ?? '',
      cliente: nombreDelCliente(caja, encargo),
      encargo: encargo,
      anticipo: anticipo,
    );
    return Hoja(
      titulo: documento.titulo,
      contenido: [
        Text(
          documento.negocio,
          textAlign: TextAlign.center,
          style: estilos.titleMedium,
        ),
        for (final cosa in documento.cosas)
          Text(cosa, style: estilos.bodyLarge),
        const Divider(),
        for (final (nombre, valor) in documento.datos) Dato(nombre, valor),
        const Divider(),
        Text(
          documento.leyenda,
          textAlign: TextAlign.center,
          style: estilos.bodyMedium,
        ),
        if (anticipo.fotoId case final foto?) FotoDeLinea(caja: caja, id: foto),
      ],
    );
  }
}
