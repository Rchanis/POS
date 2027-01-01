import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/dinero_del_viaje.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'cambiar_precio.dart';
import 'con_panel.dart';
import 'dinero_del_viaje.dart';
import 'errores.dart';
import 'lista_de_compras.dart';
import 'piezas.dart';

/// Los Viajes cerrados, del más nuevo al más viejo. Pide conexión.
class ViajesAnteriores extends StatefulWidget {
  const ViajesAnteriores({super.key, required this.caja});

  final Caja caja;

  @override
  State<ViajesAnteriores> createState() => _ViajesAnterioresState();
}

class _ViajesAnterioresState extends State<ViajesAnteriores> {
  late Future<List<ViajeAnterior>> _viajes = _pedir();
  String? _abierto;

  Future<List<ViajeAnterior>> _pedir() =>
      widget.caja.compras.dinero.anteriores()..ignore(); // lo muestra Cargado

  void _cargar() {
    if (!mounted) return;
    setState(() {
      _viajes = _pedir();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Cargado(
      futuro: _viajes,
      reintentar: _cargar,
      construir: (viajes) {
        final abierto = viajes.where((v) => v.id == _abierto).firstOrNull;
        return PantallaConPanel(
          panelAbierto: abierto != null,
          alVolver: () => setState(() => _abierto = null),
          contenido: viajes.isEmpty
              ? Vacio(textos.sinViajesAnteriores)
              : ListView(
                  children: [
                    for (final v in viajes) _fila(textos, v),
                    // Los que manda el servidor.
                    if (viajes.length == 50)
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(textos.soloLosUltimosViajes),
                      ),
                  ],
                ),
          panel: abierto == null
              ? Vacio(textos.viajesPanelVacio)
              : _detalle(textos, abierto),
        );
      },
    );
  }

  Widget _fila(Textos textos, ViajeAnterior viaje) {
    final resumen = viaje.resumen;
    final estilos = Theme.of(context).textTheme;
    return Fila(
      titulo: fecha(viaje.llegoEl),
      detalle: [
        textos.cuantasCosas(viaje.cosas.length),
        quetzales(resumen.comprado),
        textos.gastosPor(quetzales(resumen.gastos)),
        if (resumen.sinPrecio > 0) textos.faltanPrecios(resumen.sinPrecio),
      ].join(' · '),
      derecha: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(quetzales(resumen.ganancia), style: estilos.titleSmall),
          Text(textos.gananciaEsperada, style: estilos.bodyMedium),
        ],
      ),
      elegida: viaje.id == _abierto,
      alTocar: () => setState(() => _abierto = viaje.id),
    );
  }

  Widget _detalle(Textos textos, ViajeAnterior viaje) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(
              textos.viajeDel(fecha(viaje.llegoEl)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            CuentasDelViaje(
              caja: widget.caja,
              viajeId: viaje.id,
              dinero: viaje.dinero,
              resumen: viaje.resumen,
              alCambiar: _cargar,
            ),
          ],
        ),
      ),
      EncabezadoDeGrupo(textos.cuantasCosas(viaje.cosas.length)),
      for (final cosa in viaje.cosas)
        Fila(
          titulo: '${cantidad(cosa.revision.cantidad)} × ${cosa.nombre}',
          detalle: switch (cosa.revision.ganancia) {
            final ganancia? => textoDeGanancia(textos, ganancia),
            null => '',
          },
          derecha: switch (cosa.revision.totalPagado) {
            final pagado? => Text(
              quetzales(pagado),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            null => Text(
              textos.sinPrecio,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          },
        ),
    ],
  );
}
