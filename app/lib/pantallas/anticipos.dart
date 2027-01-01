import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/anticipo.dart';
import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/cola.dart';
import '../caja/encargo.dart';
import '../documentos.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'cancelar_encargo.dart';
import 'encargos.dart';
import 'entregar.dart';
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
    final porConfirmar = caja.cancelaciones.porConfirmar(encargo.id) != null;
    final aFavor =
        caja.encargos.cliente(encargo.clienteId)?.aFavor ?? Decimal.zero;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (encargo.cancelacion case final cancelacion?)
          Text(
            textos.canceladoPor(
              nombreDelMotivo(textos, cancelacion.motivo),
              cancelacion.usuario,
              fechaHora(cancelacion.canceladoEn),
            ),
            style: estilos.bodyLarge,
          ),
        if (encargo.abierto)
          Dato(textos.totalPorEntregar, quetzales(encargo.totalPorEntregar)),
        for (final a in encargo.anticipos)
          _Movimiento(
            key: ValueKey(a.id),
            titulo: textos.anticipoNumero(a.numero),
            detalles: [fecha(a.recibidoEn), nombreDelMetodo(textos, a.metodo)],
            porSubir: a.porSubir,
            monto: a.monto,
            alTocar: () => _verAnticipo(context, caja, encargo, a),
          ),
        for (final v in encargo.ventas)
          _Movimiento(
            key: ValueKey(v.id),
            titulo: textos.ticketNumero(v.numero),
            detalles: [
              fecha(v.vendidaEn),
              if (v.repetida) textos.ventaRepetida,
            ],
            porSubir: v.porSubir,
            monto: v.total,
            alTocar: () => verTicket(context, caja, encargo, v),
          ),
        for (final d in encargo.devueltos)
          _Movimiento(
            key: ValueKey(d.id),
            titulo: d.metodo == MetodoDePago.saldoAFavor
                ? textos.pasoASaldoAFavor
                : textos.anticipoDevuelto,
            detalles: [
              fecha(d.devueltoEn),
              if (d.metodo != MetodoDePago.saldoAFavor)
                nombreDelMetodo(textos, d.metodo),
            ],
            porSubir: d.porSubir,
            monto: d.monto,
          ),
        if (encargo.quedado > Decimal.zero)
          Dato(textos.laTiendaSeQuedo, quetzales(encargo.quedado)),
        if (encargo.abierto &&
            encargo.ventas.isNotEmpty &&
            encargo.dejado > Decimal.zero)
          Dato(textos.anticipoSinUsar, quetzales(encargo.dejado)),
        if (encargo.sobra > Decimal.zero)
          Franja(
            encargo.abierto
                ? textos.sobraAyuda(quetzales(encargo.sobra))
                : textos.hayQueDevolver(quetzales(encargo.sobra)),
          ),
        if (!encargo.abierto && encargo.sobra > Decimal.zero)
          OutlinedButton(
            onPressed: () => devolverLoQueSobra(context, caja, encargo.id),
            child: Text(textos.devolver),
          ),
        if (!encargo.abierto && encargo.falta > Decimal.zero) ...[
          Franja(textos.anticipoUsadoDosVeces(quetzales(encargo.falta))),
          OutlinedButton(
            onPressed: () => recibirAnticipo(context, caja, encargo.id),
            child: Text(textos.cobrarLoQueFalta),
          ),
        ],
        if (encargo.abierto) ...[
          Dato(textos.falta, quetzales(encargo.falta), grande: true),
          if (aFavor > Decimal.zero)
            Text(
              textos.tieneAFavor(quetzales(aFavor)),
              style: estilos.bodyLarge,
            ),
          Text(textos.precioPuedeCambiar, style: estilos.bodyMedium),
          if (!porConfirmar &&
              encargo.falta > Decimal.zero &&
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

/// Dinero que entró o salió de un Encargo.
class _Movimiento extends StatelessWidget {
  const _Movimiento({
    super.key,
    required this.titulo,
    required this.detalles,
    required this.porSubir,
    required this.monto,
    this.alTocar,
  });

  final String titulo;
  final List<String> detalles;
  final OperacionPendiente? porSubir;
  final Decimal monto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      onTap: alTocar,
      title: Text(titulo, style: estilos.bodyLarge),
      subtitle: Text(
        [
          ...detalles,
          if (porSubir case final op?)
            op.rechazo == null ? textos.sinSubir : textos.noSeSubio,
        ].join(' · '),
        style: estilos.bodyMedium,
      ),
      trailing: Text(quetzales(monto), style: estilos.bodyLarge),
    );
  }
}

/// Sin Turno abierto pide primero el Fondo inicial y sigue. Al guardar muestra el documento.
Future<void> recibirAnticipo(
  BuildContext context,
  Caja caja,
  String encargoId,
) async {
  if (!await pedirTurno(context, caja) || !context.mounted) return;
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
  await _verAnticipo(context, caja, encargo, anticipo);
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
    final monto = leerNumero(_monto.text)!;
    try {
      if (_metodo == MetodoDePago.saldoAFavor) {
        final anticipo = await _caja.cancelaciones.usarSaldoAFavor(
          widget.encargoId,
          monto,
        );
        if (mounted) Navigator.pop(context, anticipo);
        return;
      }
      final anticipo = await _caja.turnos.recibir(
        widget.encargoId,
        monto: monto,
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

  void _poner(Decimal monto) => setState(() => _monto.text = '$monto');

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _caja, builder: (context, _) => _hoja());

  Widget _hoja() {
    final textos = Textos.of(context);
    final encargo = _caja.encargos.lista
        .where((e) => e.id == widget.encargoId)
        .firstOrNull;
    final falta = encargo?.falta ?? Decimal.zero;
    final aFavor =
        _caja.encargos.cliente(encargo?.clienteId ?? '')?.aFavor ??
        Decimal.zero;
    final conSaldo = _metodo == MetodoDePago.saldoAFavor;
    final monto = leerNumero(_monto.text);
    final deMas = monto != null && monto > falta;
    final noAlcanza = conSaldo && monto != null && monto > aFavor;
    final conComprobante =
        _caja.configuracion?.conComprobante.contains(_metodo) ?? false;
    final bien =
        monto != null &&
        !deMas &&
        !noAlcanza &&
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
                      : noAlcanza
                      ? textos.soloTieneAFavor(quetzales(aFavor))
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
                    if (m != MetodoDePago.saldoAFavor ||
                        conSaldo ||
                        aFavor > Decimal.zero)
                      (m, nombreDelMetodo(textos, m)),
                ],
                elegida: _metodo,
                alElegir: (m) => setState(() => _metodo = m),
              ),
              if (conSaldo) Text(textos.tieneAFavor(quetzales(aFavor))),
              if (conComprobante) ...[
                Text(
                  textos.comprobanteDePago,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                ComprobanteDePago(
                  referencia: _referencia,
                  foto: _foto,
                  alEscribir: () => setState(() {}),
                  alCambiarFoto: (foto) => setState(() => _foto = foto),
                  alFallar: (error) =>
                      setState(() => _error = textoDeError(textos, error)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// La referencia escrita, una foto o las dos cosas.
class ComprobanteDePago extends StatelessWidget {
  const ComprobanteDePago({
    super.key,
    required this.referencia,
    required this.foto,
    required this.alEscribir,
    required this.alCambiarFoto,
    required this.alFallar,
  });

  final TextEditingController referencia;
  final Uint8List? foto;
  final VoidCallback alEscribir;
  final ValueChanged<Uint8List?> alCambiarFoto;
  final ValueChanged<Object> alFallar;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        TextField(
          controller: referencia,
          maxLength: 100,
          onChanged: (_) => alEscribir(),
          decoration: InputDecoration(
            labelText: textos.referencia,
            helperText: textos.comprobanteAyuda,
            counterText: '',
          ),
        ),
        ElegirFoto(foto: foto, alCambiar: alCambiarFoto, alFallar: alFallar),
      ],
    );
  }
}

Future<void> _verAnticipo(
  BuildContext context,
  Caja caja,
  Encargo encargo,
  Anticipo anticipo,
) => abrirHoja<void>(
  context,
  caja,
  HojaDeDocumento(
    caja: caja,
    documento: documentoDeAnticipo(
      Textos.of(context),
      negocio: caja.configuracion?.negocio ?? '',
      cliente: nombreDelCliente(caja, encargo),
      encargo: encargo,
      anticipo: anticipo,
    ),
    fotos: [?anticipo.fotoId],
  ),
);

/// Un documento en pantalla, con las fotos de sus Comprobantes.
class HojaDeDocumento extends StatelessWidget {
  const HojaDeDocumento({
    super.key,
    required this.caja,
    required this.documento,
    required this.fotos,
  });

  final Caja caja;
  final Documento documento;
  final List<String> fotos;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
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
        for (final foto in fotos) FotoDeLinea(caja: caja, id: foto),
      ],
    );
  }
}
