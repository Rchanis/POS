import 'package:material_ui/material_ui.dart';

import '../api/api_pos.dart';
import '../caja/venta.dart';
import '../l10n/textos.dart';
import 'productos.dart';

/// El Dueño enciende y apaga métodos de pago y decide cuáles piden Comprobante. Pide conexión.
class PantallaMetodosPago extends StatefulWidget {
  const PantallaMetodosPago({super.key, required this.api});

  final ApiPos api;

  @override
  State<PantallaMetodosPago> createState() => _PantallaMetodosPagoState();
}

class _PantallaMetodosPagoState extends State<PantallaMetodosPago> {
  List<MetodoPago>? _metodos;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final negocio = await widget.api.get('') as Map<String, Object?>;
      setState(() => _metodos = [
            for (final m in (negocio['metodosPago'] as List<Object?>).cast<Map<String, Object?>>()) MetodoPago.deJson(m),
          ]);
    } catch (e) {
      setState(() => _error = e);
    }
  }

  Future<void> _cambiar(int i, MetodoPago metodo) async {
    final t = Textos.of(context);
    final anteriores = _metodos!;
    final nuevos = [...anteriores]..[i] = metodo;
    setState(() => _metodos = nuevos);
    try {
      await widget.api.put('/metodos-pago', [for (final m in nuevos) m.aJson()]);
    } catch (e) {
      setState(() => _metodos = anteriores);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final metodos = _metodos;
    return Scaffold(
      appBar: AppBar(title: Text(t.metodosDePago)),
      body: _error != null
          ? Center(child: Text(mensajeDeError(t, _error!)))
          : metodos == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(children: [
                  for (var i = 0; i < metodos.length; i++)
                    ListTile(
                      title: Text(metodos[i].nombre),
                      subtitle: Row(children: [
                        Checkbox(
                          value: metodos[i].pideComprobante,
                          onChanged: (v) => _cambiar(i, MetodoPago(
                              nombre: metodos[i].nombre, encendido: metodos[i].encendido, pideComprobante: v!)),
                        ),
                        Text(t.pideComprobante),
                      ]),
                      trailing: Switch(
                        value: metodos[i].encendido,
                        onChanged: metodos[i].nombre == Pago.metodoEfectivo
                            ? null
                            : (v) => _cambiar(i, MetodoPago(
                                nombre: metodos[i].nombre, encendido: v, pideComprobante: metodos[i].pideComprobante)),
                      ),
                    ),
                ]),
    );
  }
}
