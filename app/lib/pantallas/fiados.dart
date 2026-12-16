import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../documentos/compartir.dart';
import '../documentos/estado_de_cuenta.dart';
import '../dominio/dinero.dart';
import '../formato.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// "Fiados": a quién cobrar, del Saldo más alto al más bajo. Solo el Dueño; pide conexión.
class PantallaFiados extends StatefulWidget {
  const PantallaFiados({super.key, required this.api, required this.negocio});

  final ApiPos api;
  final String negocio;

  @override
  State<PantallaFiados> createState() => _PantallaFiadosState();
}

class _PantallaFiadosState extends State<PantallaFiados> {
  late Future<List<Map<String, Object?>>> _fiados = _cargar();

  Future<List<Map<String, Object?>>> _cargar() async =>
      (await widget.api.get('/fiados') as List<Object?>).cast<Map<String, Object?>>();

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.fiados)),
      body: FutureBuilder(
        future: _fiados,
        builder: (context, estado) {
          if (estado.hasError) return Center(child: Text(mensajeDeError(t, estado.error!)));
          final fiados = estado.data;
          if (fiados == null) return const Center(child: CircularProgressIndicator());
          if (fiados.isEmpty) return Center(child: Text(t.sinFiados));
          return ListView(children: [
            for (final f in fiados)
              ListTile(
                title: Text(f['nombre'] as String),
                subtitle: Text([
                  f['telefono'] as String,
                  switch (f['diasDesdeUltimoAbono']) { final int dias => t.diasDesdeUltimoAbono(dias), _ => t.nuncaHaAbonado },
                  if (f['sobreLimite'] == true) t.pasoSuLimite,
                ].join(' · ')),
                trailing: Text(
                  formatoQuetzales(Dinero.deQuetzales(f['saldo'] as num)),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: f['sobreLimite'] == true ? Theme.of(context).colorScheme.error : null,
                  ),
                ),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PantallaEstadoDeCuenta(
                      api: widget.api,
                      negocio: widget.negocio,
                      clienteId: f['id'] as String,
                      cliente: f['nombre'] as String,
                    ),
                  ));
                  setState(() => _fiados = _cargar());
                },
              ),
          ]);
        },
      ),
    );
  }
}

/// Estado de cuenta de un Cliente: cada movimiento con el Saldo después, y "Enviar estado de cuenta" por WhatsApp.
class PantallaEstadoDeCuenta extends StatefulWidget {
  const PantallaEstadoDeCuenta({
    super.key,
    required this.api,
    required this.negocio,
    required this.clienteId,
    required this.cliente,
  });

  final ApiPos api;
  final String negocio;
  final String clienteId;
  final String cliente;

  @override
  State<PantallaEstadoDeCuenta> createState() => _PantallaEstadoDeCuentaState();
}

class _PantallaEstadoDeCuentaState extends State<PantallaEstadoDeCuenta> {
  late final Future<List<MovimientoCuenta>> _movimientos = () async {
    final lista = await widget.api.get('/clientes/${widget.clienteId}/cuenta') as List<Object?>;
    return [for (final m in lista.cast<Map<String, Object?>>()) MovimientoCuenta.deJson(m)];
  }();

  Future<void> _enviar(List<MovimientoCuenta> movimientos) => Compartir.comoTexto(EstadoDeCuenta.documento(
        negocio: widget.negocio,
        cliente: widget.cliente,
        movimientos: movimientos,
        ahora: DateTime.now(),
        t: Textos.of(context),
      ));

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    return FutureBuilder(
      future: _movimientos,
      builder: (context, estado) {
        final movimientos = estado.data;
        return Scaffold(
          appBar: AppBar(title: Text(t.estadoDeCuentaDe(widget.cliente))),
          floatingActionButton: movimientos == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _enviar(movimientos),
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(t.enviarEstadoDeCuenta),
                ),
          body: estado.hasError
              ? Center(child: Text(mensajeDeError(t, estado.error!)))
              : movimientos == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(children: [
                      for (final m in movimientos.reversed)
                        ListTile(
                          title: Text('${t.tipoDeMovimientoDeCuenta(m.tipo)} ${m.numero ?? ''}'),
                          subtitle: Text('${formatoFecha(m.fechaHora)} ${formatoHora(m.fechaHora)}'),
                          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('${m.monto.esNegativo ? '-' : '+'}${formatoQuetzales(m.monto.esNegativo ? -m.monto : m.monto)}'),
                            Text(t.saldoDespues(formatoQuetzales(m.saldoDespues)), style: Theme.of(context).textTheme.bodySmall),
                          ]),
                        ),
                    ]),
        );
      },
    );
  }
}
