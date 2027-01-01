import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'errores.dart';
import 'hoja.dart';
import 'piezas.dart';

/// El Dueño decide si un Cliente "Puede fiar" y hasta cuánto. Pide conexión.
class FiadoDelCliente extends StatefulWidget {
  const FiadoDelCliente({super.key, required this.caja, required this.cliente});

  final Caja caja;
  final Cliente cliente;

  @override
  State<FiadoDelCliente> createState() => _FiadoDelClienteState();
}

class _FiadoDelClienteState extends State<FiadoDelCliente> {
  late bool _puede = widget.cliente.puedeFiar;
  late String _limite = widget.cliente.limite?.toString() ?? '';
  bool _guardando = false;
  String? _error;

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.caja.entregas.cambiarFiado(
        widget.cliente.id,
        puedeFiar: _puede,
        limite: leerNumero(_limite, cero: true),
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
    final bien =
        _limite.trim().isEmpty || leerNumero(_limite, cero: true) != null;
    return Hoja(
      titulo: textos.fiadoDe(widget.cliente.nombre),
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: textos.guardar,
        alTocar: bien && !_guardando ? _guardar : null,
      ),
      contenido: [
        Dato(textos.saldo, quetzales(widget.cliente.saldo)),
        Bloqueable(
          bloqueado: _guardando,
          child: Column(
            spacing: 14,
            children: [
              Interruptor(
                nombre: textos.puedeFiar,
                encendido: _puede,
                alCambiar: (v) => setState(() => _puede = v),
              ),
              Campo(
                etiqueta: textos.limiteDeFiado,
                inicial: _limite,
                numero: true,
                invalido: !bien,
                alCambiar: (v) => setState(() => _limite = v),
              ),
            ],
          ),
        ),
        Text(
          textos.limiteDeFiadoAyuda,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// En la configuración del Dueño: qué pasa al llegar al Límite. Pide conexión.
class ReglaDelLimite extends StatefulWidget {
  const ReglaDelLimite({super.key, required this.caja});

  final Caja caja;

  @override
  State<ReglaDelLimite> createState() => _ReglaDelLimiteState();
}

class _ReglaDelLimiteState extends State<ReglaDelLimite> {
  bool _guardando = false;

  Future<void> _cambiar(bool bloquea) async {
    setState(() => _guardando = true);
    try {
      await widget.caja.cambiarLimiteBloquea(bloquea);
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
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(textos.fiado, style: estilos.titleMedium),
          Interruptor(
            nombre: textos.limiteBloquea,
            encendido: widget.caja.configuracion!.limiteBloquea,
            alCambiar: _guardando ? null : _cambiar,
          ),
          Text(textos.limiteBloqueaAyuda, style: estilos.bodyMedium),
        ],
      ),
    );
  }
}

/// En el inicio del Dueño: los que deben más de su Límite.
class ClientesSobreSuLimite extends StatelessWidget {
  const ClientesSobreSuLimite({super.key, required this.caja});

  final Caja caja;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final suyos = caja.entregas.sobreSuLimite;
    if (suyos.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 24, 14, 8),
          child: Text(
            textos.sobreSuLimite,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final c in suyos)
          Fila(
            titulo: c.nombre,
            detalle: textos.debeYLimite(
              quetzales(c.saldo),
              quetzales(c.limite!),
            ),
            alTocar: () => abrirHoja<void>(
              context,
              caja,
              FiadoDelCliente(caja: caja, cliente: c),
            ),
          ),
      ],
    );
  }
}
