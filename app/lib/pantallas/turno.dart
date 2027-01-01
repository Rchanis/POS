import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/anticipo.dart';
import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/cola.dart';
import '../caja/dinero_del_viaje.dart';
import '../caja/venta.dart';
import '../documentos.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'encargos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';

/// En el inicio: el Turno de esta Caja y, para el Dueño, cuánto dinero es de Clientes.
class ResumenDeCaja extends StatelessWidget {
  const ResumenDeCaja({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final conEncargos = caja.encendida(Funcion.encargos);
    // Las que mueven la gaveta.
    final conTurnos = conEncargos || caja.encendida(Funcion.compras);
    final registrada = caja.turnos.registrada;
    final abierto = caja.turnos.abierto;
    final deMas = caja.encargos.anticiposDeMas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (registrada != null && (conTurnos || abierto != null)) ...[
          const SizedBox(height: 12),
          Text(registrada.nombre, style: estilos.titleMedium),
          Text(
            abierto == null
                ? textos.sinTurno
                : textos.turnoAbierto(
                    fechaHora(abierto.abiertoEn),
                    abierto.usuario,
                  ),
            style: estilos.bodyLarge,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              abierto == null
                  ? FilledButton(
                      onPressed: () => abrirHoja<bool>(
                        context,
                        caja,
                        AbrirTurno(caja: caja),
                      ),
                      child: Text(textos.abrirTurno),
                    )
                  : OutlinedButton(
                      onPressed: () => _cortar(context),
                      child: Text(textos.corteDeCaja),
                    ),
              if (registrada.turno case final ultimo? when ultimo.corte != null)
                OutlinedButton(
                  onPressed: () => abrirHoja<void>(
                    context,
                    caja,
                    ResultadoDelCorte(turno: ultimo),
                  ),
                  child: Text(textos.verUltimoCorte),
                ),
            ],
          ),
        ],
        if (conEncargos && caja.usuario!.esDueno) ...[
          const SizedBox(height: 12),
          Dato(
            textos.anticiposPorEntregar,
            quetzales(caja.encargos.anticiposPorEntregar),
          ),
          if (deMas > Decimal.zero)
            Dato(textos.anticiposDeMas, quetzales(deMas)),
          Text(textos.anticiposPorEntregarAyuda, style: estilos.bodyMedium),
        ],
      ],
    );
  }

  Future<void> _cortar(BuildContext context) async {
    final guardado = await abrirHoja<bool>(context, caja, _Cortar(caja: caja));
    final turno = caja.usuario == null ? null : caja.turnos.registrada?.turno;
    if (guardado != true || turno?.corte == null || !context.mounted) return;
    await abrirHoja<void>(context, caja, ResultadoDelCorte(turno: turno!));
  }
}

/// Para recibir o devolver dinero: sin Turno abierto pide primero el Fondo inicial. Falso si no quedó abierto.
Future<bool> pedirTurno(BuildContext context, Caja caja) async {
  if (caja.turnos.registrada == null) {
    avisar(context, Textos.of(context).noEsCaja);
    return false;
  }
  if (caja.turnos.abierto != null) return true;
  return await abrirHoja<bool>(context, caja, AbrirTurno(caja: caja)) ?? false;
}

/// Devuelve verdadero si lo abrió.
class AbrirTurno extends StatelessWidget {
  const AbrirTurno({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PedirMonto(
      titulo: textos.abrirTurno,
      etiqueta: textos.fondoInicial,
      ayuda: textos.fondoInicialAyuda,
      boton: textos.abrirTurno,
      guardar: caja.turnos.abrir,
    );
  }
}

/// A ciegas: no dice cuánto se espera hasta que el conteo está guardado.
class _Cortar extends StatelessWidget {
  const _Cortar({required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return PedirMonto(
      titulo: textos.corteDeCaja,
      etiqueta: textos.efectivoContado,
      ayuda: textos.corteAyuda,
      boton: textos.guardarCorte,
      guardar: caja.turnos.cortar,
    );
  }
}

/// Devuelve verdadero si lo guardó.
class PedirMonto extends StatefulWidget {
  const PedirMonto({
    super.key,
    required this.titulo,
    required this.etiqueta,
    required this.ayuda,
    required this.boton,
    required this.guardar,
    this.cero = true,
  });

  final String titulo;
  final String etiqueta;
  final String ayuda;
  final String boton;
  final Future<void> Function(Decimal monto) guardar;

  /// Si se puede escribir 0.
  final bool cero;

  @override
  State<PedirMonto> createState() => _PedirMontoState();
}

class _PedirMontoState extends State<PedirMonto> {
  final _monto = TextEditingController();
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  Future<void> _guardar(Decimal monto) async {
    setState(() => _guardando = true);
    try {
      await widget.guardar(monto);
      if (mounted) Navigator.pop(context, true);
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
    final monto = leerNumero(_monto.text, cero: widget.cero);
    return Hoja(
      titulo: widget.titulo,
      error: _error,
      pie: BotonDePie(
        texto: widget.boton,
        alTocar: monto == null || _guardando ? null : () => _guardar(monto),
      ),
      contenido: [
        Text(widget.ayuda, style: Theme.of(context).textTheme.bodyLarge),
        TextField(
          controller: _monto,
          autofocus: true,
          enabled: !_guardando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: widget.etiqueta,
            hintText: 'Q',
            errorText: _monto.text.trim().isEmpty || monto != null
                ? null
                : Textos.of(context).numeroInvalido,
          ),
        ),
      ],
    );
  }
}

class ResultadoDelCorte extends StatelessWidget {
  const ResultadoDelCorte({super.key, required this.turno});

  /// Ya cortado.
  final Turno turno;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final tema = Theme.of(context);
    final corte = turno.corte!;
    final diferencia = corte.diferencia;
    final devuelto = turno.devuelto(MetodoDePago.efectivo).$2;
    const otros = [MetodoDePago.tarjeta, MetodoDePago.transferencia];
    // Lo que no está en la gaveta: título y, por método, cuántos y cuánto.
    final fuera = [
      (
        textos.ventasConOtros,
        [
          for (final f in FormaDePago.values)
            if (f != FormaDePago.efectivo)
              (nombreDeForma(textos, f), turno.cobrado(f)),
        ],
      ),
      (
        textos.otrosMetodos,
        [
          for (final m in otros)
            (nombreDelMetodo(textos, m), turno.recibido(m)),
        ],
      ),
      (
        textos.devueltosConOtros,
        [
          for (final m in otros)
            (nombreDelMetodo(textos, m), turno.devuelto(m)),
        ],
      ),
    ].where((g) => g.$2.any((m) => m.$2.$1 > 0));
    return Hoja(
      titulo: textos.corteDeCaja,
      contenido: [
        Text(
          diferencia == Decimal.zero
              ? textos.cuadra
              : diferencia < Decimal.zero
              ? textos.faltante(quetzales(-diferencia))
              : textos.sobrante(quetzales(diferencia)),
          style: tema.textTheme.headlineSmall?.copyWith(
            color: diferencia == Decimal.zero
                ? tema.colorScheme.tertiary
                : tema.colorScheme.error,
          ),
        ),
        Dato(
          textos.corteAbierto,
          '${fechaHora(turno.abiertoEn)} · ${turno.usuario}',
        ),
        Dato(
          textos.corteCerrado,
          '${fechaHora(corte.cortadoEn)} · ${corte.usuario}',
        ),
        const Divider(),
        Text(textos.enEfectivo, style: tema.textTheme.titleSmall),
        Dato(textos.fondoInicial, quetzales(turno.fondoInicial)),
        if (turno.cobrado(FormaDePago.efectivo) case (final cuantos, final suma)
            when cuantos > 0)
          Dato(textos.ventas, quetzales(suma)),
        if (turno.recibido(MetodoDePago.efectivo)
            case (final cuantos, final suma) when cuantos > 0)
          Dato(textos.anticipos, quetzales(suma)),
        if (devuelto > Decimal.zero)
          Dato(textos.anticiposDevueltos, quetzales(-devuelto)),
        if (turno.salidas.isNotEmpty)
          Dato(textos.salidasDeEfectivo, quetzales(-turno.sacado)),
        Dato(textos.esperado, quetzales(corte.esperado)),
        Dato(textos.contado, quetzales(corte.contado)),
        for (final (titulo, metodos) in fuera) ...[
          const Divider(),
          Text(titulo, style: tema.textTheme.titleSmall),
          for (final (metodo, (cuantos, suma)) in metodos)
            if (cuantos > 0)
              Dato(textos.metodoConCuantos(metodo, cuantos), quetzales(suma)),
        ],
        if (fuera.isNotEmpty)
          Text(textos.otrosMetodosAyuda, style: tema.textTheme.bodyMedium),
      ],
    );
  }
}

/// Aperturas, Anticipos, entregas, devoluciones, Salidas de efectivo y Cortes que no subieron. Solo se reintentan:
/// nunca se descartan.
class MovimientosFallidos extends StatelessWidget {
  const MovimientosFallidos({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return ListenableBuilder(
      listenable: caja,
      builder: (context, _) => Hoja(
        titulo: textos.noSePudieronSubir,
        contenido: [
          Text(
            textos.movimientosAyuda,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (caja.usuario != null)
            for (final op in caja.turnos.fallidas) ...[
              Text(
                _nombre(textos, op),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Franja(textoDeError(textos, Rechazo(op.rechazo!)), falla: true),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => caja.cola.reintentar(op.id),
                  child: Text(textos.reintentar),
                ),
              ),
            ],
        ],
      ),
    );
  }

  String _nombre(Textos textos, OperacionPendiente op) {
    String cuando(String campo) =>
        fechaHora(DateTime.parse(op.datos[campo] as String));
    switch (op.tipo) {
      case 'turno':
        return '${textos.abrirTurno} · ${cuando('abiertoEn')}';
      case 'corte':
        return '${textos.corteDeCaja} · ${cuando('cortadoEn')}';
      case DineroDeCaja.tipoSalida:
        return [
          textos.salidaDeEfectivo,
          quetzales(Decimal.parse(op.datos['monto'] as String)),
          cuando('en'),
        ].join(' · ');
      default:
        final (que, monto) = switch (op.tipo) {
          'venta' => (
            textos.ticketNumero(Venta.deLaCola(op).numero),
            Venta.deLaCola(op).total,
          ),
          'devolucion_de_anticipo' => (
            textos.anticipoDevuelto,
            AnticipoDevuelto.deLaCola(op)!.monto,
          ),
          _ => (
            textos.anticipoNumero(Anticipo.deLaCola(op).numero),
            Anticipo.deLaCola(op).monto,
          ),
        };
        final encargo = caja.encargos.lista
            .where((e) => e.id == op.datos['encargoId'])
            .firstOrNull;
        return [
          que,
          quetzales(monto),
          if (encargo != null) nombreDelCliente(caja, encargo),
        ].join(' · ');
    }
  }
}

/// En la configuración del Dueño: registrar esta Caja y pedir Comprobante. Pide conexión.
class EsteDispositivo extends StatefulWidget {
  const EsteDispositivo({super.key, required this.caja});

  final Caja caja;

  @override
  State<EsteDispositivo> createState() => _EsteDispositivoState();
}

class _EsteDispositivoState extends State<EsteDispositivo> {
  bool _guardando = false;

  Future<void> _hacer(Future<void> Function() cambio) async {
    setState(() => _guardando = true);
    try {
      await cambio();
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    final caja = widget.caja;
    final registrada = caja.turnos.registrada;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(textos.esteDispositivo, style: estilos.titleMedium),
          if (registrada != null)
            Text(
              textos.cajaRegistrada(registrada.nombre, registrada.serie),
              style: estilos.bodyLarge,
            )
          else ...[
            Text(textos.registrarCajaAyuda, style: estilos.bodyMedium),
            FilledButton(
              onPressed: _guardando
                  ? null
                  : () => _hacer(caja.turnos.registrar),
              child: Text(textos.registrarCaja),
            ),
          ],
          if (caja.encendida(Funcion.encargos)) ...[
            Text(textos.pedirComprobante, style: estilos.titleMedium),
            Text(textos.pedirComprobanteAyuda, style: estilos.bodyMedium),
            for (final m in MetodoDePago.deDinero)
              if (m != MetodoDePago.efectivo)
                Interruptor(
                  key: ValueKey('comprobante-${m.name}'),
                  nombre: nombreDelMetodo(textos, m),
                  encendido: caja.configuracion!.conComprobante.contains(m),
                  alCambiar: _guardando
                      ? null
                      : (v) => _hacer(() => caja.pedirComprobante(m, v)),
                ),
          ],
        ],
      ),
    );
  }
}
