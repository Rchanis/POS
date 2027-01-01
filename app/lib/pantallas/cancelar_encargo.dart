import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/anticipo.dart';
import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/cancelacion.dart';
import '../caja/encargo.dart';
import '../documentos.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';
import 'turno.dart';

String nombreDelMotivo(Textos textos, MotivoDeCancelar motivo) =>
    switch (motivo) {
      MotivoDeCancelar.noSeConsiguio => textos.noSeConsiguio,
      MotivoDeCancelar.yaNoLoQuiere => textos.yaNoLoQuiere,
    };

/// Cancela lo que falta por entregar de un Encargo y decide qué pasa con el Anticipo. Pide conexión.
Future<void> cancelarEncargo(
  BuildContext context,
  Caja caja,
  String encargoId,
) async {
  final hecho = await abrirHoja<bool>(
    context,
    caja,
    _CancelarEncargo(caja: caja, encargoId: encargoId),
  );
  if ((hecho ?? false) && context.mounted) {
    avisar(context, Textos.of(context).encargoCancelado);
  }
}

class _CancelarEncargo extends StatefulWidget {
  const _CancelarEncargo({required this.caja, required this.encargoId});

  final Caja caja;
  final String encargoId;

  @override
  State<_CancelarEncargo> createState() => _CancelarEncargoState();
}

class _CancelarEncargoState extends State<_CancelarEncargo> {
  MotivoDeCancelar? _motivo;
  DestinoDelAnticipo? _elegido;
  bool _enEfectivo = false;
  bool _guardando = false;
  String? _error;

  /// Si no se consiguió, siempre se devuelve todo.
  DestinoDelAnticipo? get _destino => _motivo == MotivoDeCancelar.noSeConsiguio
      ? DestinoDelAnticipo.devolver
      : _elegido;

  Future<void> _cancelar(Encargo encargo) async {
    final caja = widget.caja;
    final partes = encargo.comoLoPago;
    final saleDinero =
        _destino == DestinoDelAnticipo.devolver &&
        partes.keys.any((m) => _enEfectivo || m != MetodoDePago.saldoAFavor);
    if (saleDinero && !await pedirTurno(context, caja)) return;
    if (!mounted) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final hecho = await caja.cancelaciones.cancelar(
        encargo,
        motivo: _motivo!,
        destino: _destino,
        enEfectivo: _enEfectivo,
      );
      if (mounted) Navigator.pop(context, hecho);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = textoDeError(Textos.of(context), error);
      });
      if (error is Rechazo) caja.sincronizar().ignore();
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.caja, builder: (_, _) => _hoja());

  Widget _hoja() {
    final textos = Textos.of(context);
    final encargo = widget.caja.encargos.lista
        .where((e) => e.id == widget.encargoId)
        .firstOrNull;
    if (encargo == null || !encargo.abierto) {
      return Hoja(
        titulo: textos.cancelarEncargo,
        error: _error,
        contenido: [if (_error == null) Text(textos.errorEncargoCerrado)],
      );
    }
    if (encargo.dejado != Decimal.zero &&
        !(widget.caja.usuario?.esDueno ?? false)) {
      return Hoja(
        titulo: textos.cancelarEncargo,
        contenido: [Franja(textos.errorCancelarPideDueno)],
      );
    }
    final estilos = Theme.of(context).textTheme;
    final partes = encargo.comoLoPago;
    final monto = partes.values.fold(Decimal.zero, (s, m) => s + m);
    final hay = monto > Decimal.zero;
    final listo = _motivo != null && (!hay || _destino != null);
    return Hoja(
      titulo: textos.cancelarEncargo,
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: textos.cancelarEncargo,
        alTocar: listo && !_guardando ? () => _cancelar(encargo) : null,
      ),
      contenido: [
        Bloqueable(
          bloqueado: _guardando,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Text(textos.quePaso, style: estilos.titleSmall),
              Opciones(
                opciones: [
                  for (final m in MotivoDeCancelar.values)
                    (m, nombreDelMotivo(textos, m)),
                ],
                elegida: _motivo,
                alElegir: (m) => setState(() => _motivo = m),
              ),
              if (hay) ...[
                Dato(textos.anticipoQueDejo, quetzales(monto)),
                if (_motivo == MotivoDeCancelar.yaNoLoQuiere) ...[
                  Text(
                    textos.queHacemosConElAnticipo,
                    style: estilos.titleSmall,
                  ),
                  Opciones(
                    opciones: [
                      (DestinoDelAnticipo.devolver, textos.devolverlo),
                      (DestinoDelAnticipo.aFavor, textos.dejarloAFavor),
                      (DestinoDelAnticipo.quedarse, textos.quedarnoslo),
                    ],
                    elegida: _elegido,
                    alElegir: (d) => setState(() => _elegido = d),
                  ),
                ],
                if (_motivo != null) ..._queSeHace(textos, monto, partes),
              ],
              Text(textos.siYaSeCompro, style: estilos.bodyMedium),
              if (encargo.ventas.isNotEmpty)
                Text(textos.loEntregadoNoCambia, style: estilos.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _queSeHace(
    Textos textos,
    Decimal monto,
    Map<MetodoDePago, Decimal> partes,
  ) => switch (_destino) {
    null => const [],
    DestinoDelAnticipo.aFavor => [Text(textos.dejarloAFavorAyuda)],
    DestinoDelAnticipo.quedarse => [
      Text(textos.quedarnosloAyuda(quetzales(monto))),
    ],
    DestinoDelAnticipo.devolver => [
      Franja(textos.devuelvaleTodo(quetzales(monto))),
      if (partes.keys.any((m) => m != MetodoDePago.efectivo)) ...[
        Text(
          textos.comoLoDevuelve,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Opciones(
          opciones: [
            (false, textos.comoLoPagoElCliente),
            (true, textos.todoEnEfectivo),
          ],
          elegida: _enEfectivo,
          alElegir: (v) => setState(() => _enEfectivo = v),
        ),
        if (!_enEfectivo)
          for (final MapEntry(key: metodo, value: parte) in partes.entries)
            Dato(nombreDelMetodo(textos, metodo), quetzales(parte)),
      ],
    ],
  };
}

/// En el detalle: se perdió la respuesta y todavía no se sabe qué pasó.
class PorConfirmar extends StatelessWidget {
  const PorConfirmar({super.key, required this.caja, required this.encargo});

  final Caja caja;
  final Encargo encargo;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final op = caja.cancelaciones.porConfirmar(encargo.id);
    if (op == null) return const SizedBox();
    return Franja(
      op.datos.containsKey('motivo')
          ? textos.cancelacionPorConfirmar
          : textos.saldoPorConfirmar,
      falla: true,
      accion: TextButton(
        onPressed: () => caja.sincronizar().ignore(),
        child: Text(textos.reintentar),
      ),
    );
  }
}

/// Arriba de todo: lo que se pidió, se perdió la respuesta y después el servidor no quiso.
class CambiosNoHechos extends StatelessWidget {
  const CambiosNoHechos({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final cuantos = caja.cancelaciones.rechazadas.length;
    if (cuantos == 0) return const SizedBox();
    return Franja(
      textos.cancelacionesNoHechas(cuantos),
      falla: true,
      accion: TextButton(
        onPressed: () => abrirHoja<void>(context, caja, _NoHechos(caja: caja)),
        child: Text(textos.ver),
      ),
    );
  }
}

class _NoHechos extends StatelessWidget {
  const _NoHechos({required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: caja,
      builder: (context, _) => Hoja(
        titulo: textos.noSeHizo,
        contenido: [
          Text(textos.noSeHizoAyuda, style: estilos.bodyLarge),
          if (caja.usuario != null)
            for (final op in caja.cancelaciones.rechazadas) ...[
              Text(
                [
                  op.datos.containsKey('motivo')
                      ? textos.cancelarEncargo
                      : textos.saldoAFavor,
                  ?caja.encargos
                      .cliente(op.datos['clienteId'] as String)
                      ?.nombre,
                  quetzales(Decimal.parse(op.datos['monto'] as String)),
                ].join(' · '),
                style: estilos.titleSmall,
              ),
              Franja(textoDeError(textos, Rechazo(op.rechazo!)), falla: true),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => caja.cancelaciones.descartar(op),
                  child: Text(textos.entendido),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// En el inicio del Dueño: lo que la tienda les debe a sus Clientes, aunque Encargos esté apagada.
class ClientesConSaldoAFavor extends StatelessWidget {
  const ClientesConSaldoAFavor({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final suyos = [
      for (final c in caja.encargos.clientes)
        if (c.aFavor > Decimal.zero) c,
    ];
    if (suyos.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 24, 14, 8),
          child: Text(
            textos.saldosAFavor,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final c in suyos)
          Fila(
            titulo: c.nombre,
            detalle: textos.tieneAFavor(quetzales(c.aFavor)),
          ),
      ],
    );
  }
}
