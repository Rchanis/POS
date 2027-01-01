import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/dinero_del_viaje.dart';
import '../caja/lista_de_compras.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'con_panel.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';
import 'turno.dart';

/// Lo que va del Viaje abierto, al lado de la lista o de la revisión: comprado, gastos y lo que se espera ganar.
class PanelDelViaje extends StatelessWidget {
  const PanelDelViaje({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final datos = caja.compras.datos;
    if (datos == null) return Vacio(textos.comprasPanelVacio);
    final van = caja.compras.cosas.where(
      (c) => c.estado != EstadoEnLista.noHabia,
    );
    final compradas = van.where((c) => c.comprada).length;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          textos.viajeDeCompras,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Text(
          compradas == 0
              ? textos.comprasPanelVacio
              : textos.compradoDe(compradas, van.length),
        ),
        const SizedBox(height: 8),
        CuentasDelViaje(
          caja: caja,
          viajeId: datos.viajeId,
          dinero: caja.compras.dinero.delAbierto,
          resumen: caja.compras.dinero.resumen,
        ),
        const SizedBox(height: 8),
        Text(
          textos.gananciaEsperadaAyuda,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: () => sacarParaElViaje(context, caja),
            child: Text(textos.efectivoQueLleva),
          ),
        ),
      ],
    );
  }
}

/// El dinero de un Viaje, abierto o cerrado, con lo que se espera ganar y sus gastos, que se agregan y se quitan aquí.
class CuentasDelViaje extends StatelessWidget {
  const CuentasDelViaje({
    super.key,
    required this.caja,
    required this.viajeId,
    required this.dinero,
    required this.resumen,
    this.alCambiar,
  });

  final Caja caja;

  /// Nulo: todavía no se ve ninguno.
  final String? viajeId;
  final DineroDelViaje dinero;
  final ResumenDelViaje resumen;

  /// Se agregó o se quitó un gasto.
  final VoidCallback? alCambiar;

  Future<void> _agregar(BuildContext context) async {
    final anotado = await abrirHoja<bool>(
      context,
      caja,
      _HojaDeGasto(caja: caja, viajeId: viajeId),
    );
    if (anotado == true) alCambiar?.call();
  }

  Future<void> _quitar(BuildContext context, Gasto gasto) async {
    final avisos = ScaffoldMessenger.of(context);
    final textos = Textos.of(context);
    try {
      await caja.compras.dinero.quitarGasto(gasto.id);
      alCambiar?.call();
    } on Exception catch (error) {
      avisos.showSnackBar(SnackBar(content: Text(textoDeError(textos, error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (dinero.salidas.isNotEmpty)
          Dato(textos.efectivoQueSaco, quetzales(dinero.efectivo)),
        Dato(textos.estadoComprado, quetzales(resumen.comprado)),
        for (final gasto in dinero.gastos)
          Row(
            key: ValueKey(gasto.id),
            spacing: 8,
            children: [
              Expanded(child: Dato(gasto.motivo, quetzales(gasto.monto))),
              OutlinedButton(
                onPressed: () => _quitar(context, gasto),
                child: Semantics(
                  label: textos.quitarGasto(gasto.motivo),
                  excludeSemantics: true,
                  child: Text(textos.quitar),
                ),
              ),
            ],
          ),
        OutlinedButton(
          onPressed: () => _agregar(context),
          child: Text(textos.agregarGasto),
        ),
        const Divider(),
        if (caja.encendida(Funcion.encargos)) ...[
          Dato(textos.gananciaDeEncargos, quetzales(resumen.deEncargos)),
          Dato(textos.gananciaDeLaTienda, quetzales(resumen.deLaTienda)),
        ] else
          Dato(
            textos.gananciaDeLoComprado,
            quetzales(resumen.deEncargos + resumen.deLaTienda),
          ),
        Dato(textos.menosGastos, quetzales(-resumen.gastos)),
        Dato(
          textos.gananciaEsperada,
          quetzales(resumen.ganancia),
          grande: true,
        ),
        if (resumen.sinPrecio > 0)
          Text(
            textos.cosasSinPrecio(resumen.sinPrecio),
            style: estilos.titleSmall,
          ),
      ],
    );
  }
}

/// Sin Turno abierto pide primero el Fondo inicial y sigue, como al recibir un Anticipo.
Future<void> sacarParaElViaje(BuildContext context, Caja caja) async {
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
  final textos = Textos.of(context);
  await abrirHoja<bool>(
    context,
    caja,
    PedirMonto(
      titulo: textos.efectivoQueLleva,
      etiqueta: textos.monto,
      ayuda: textos.efectivoQueLlevaAyuda,
      boton: textos.sacarEfectivo,
      cero: false,
      guardar: caja.turnos.sacarParaElViaje,
    ),
  );
}

/// Devuelve verdadero si lo anotó.
class _HojaDeGasto extends StatefulWidget {
  const _HojaDeGasto({required this.caja, required this.viajeId});

  final Caja caja;
  final String? viajeId;

  @override
  State<_HojaDeGasto> createState() => _HojaDeGastoState();
}

class _HojaDeGastoState extends State<_HojaDeGasto> {
  final _motivo = TextEditingController();
  String _monto = '';
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _guardar(Decimal monto) async {
    setState(() => _guardando = true);
    try {
      await widget.caja.compras.dinero.anotarGasto(
        _motivo.text,
        monto,
        viajeId: widget.viajeId,
      );
      if (mounted) Navigator.pop(context, true);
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
    final monto = leerNumero(_monto);
    final motivo = _motivo.text.trim();
    return Hoja(
      titulo: textos.gastoDelViaje,
      error: _error,
      pie: BotonDePie(
        texto: textos.guardarGasto,
        alTocar: monto == null || motivo.isEmpty || _guardando
            ? null
            : () => _guardar(monto),
      ),
      contenido: [
        Opciones(
          opciones: [
            for (final comun in [
              textos.gasolina,
              textos.comida,
              textos.parqueo,
              textos.flete,
            ])
              (comun, comun),
          ],
          elegida: motivo,
          alElegir: (comun) => setState(() => _motivo.text = comun),
        ),
        TextField(
          controller: _motivo,
          maxLength: 100,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: textos.enQue, counterText: ''),
        ),
        Campo(
          etiqueta: textos.monto,
          inicial: '',
          numero: true,
          invalido: _monto.trim().isNotEmpty && monto == null,
          alCambiar: (t) => setState(() => _monto = t),
        ),
      ],
    );
  }
}
