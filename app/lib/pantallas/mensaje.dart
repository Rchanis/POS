import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../caja/whatsapp.dart';
import '../textos/textos.dart';
import 'hoja.dart';
import 'piezas.dart';

/// Abre un enlace fuera de la app; las pruebas la reemplazan.
Future<bool> Function(Uri enlace) lanzarEnlace = (enlace) =>
    launchUrl(enlace, mode: LaunchMode.externalApplication);

/// Falso si el dispositivo no lo pudo abrir.
Future<bool> abrirFuera(Uri enlace) async {
  try {
    return await lanzarEnlace(enlace);
  } on Exception {
    return false;
  }
}

/// Muestra [mensaje] para corregirlo y abrirlo en WhatsApp. La persona es quien lo envía:
/// la app no sabe si lo envió, y no lo dice.
Future<void> abrirMensaje(
  BuildContext context,
  Caja caja,
  Cliente cliente,
  String mensaje,
) => abrirHoja<void>(
  context,
  caja,
  _Mensaje(cliente: cliente, mensaje: mensaje),
);

class _Mensaje extends StatefulWidget {
  const _Mensaje({required this.cliente, required this.mensaje});

  final Cliente cliente;
  final String mensaje;

  @override
  State<_Mensaje> createState() => _MensajeState();
}

class _MensajeState extends State<_Mensaje> {
  late final _texto = TextEditingController(text: widget.mensaje);
  bool _copiado = false;
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    final abierto = await abrirFuera(
      enlaceDeWhatsapp(widget.cliente.telefono, _texto.text),
    );
    if (!mounted) return;
    setState(
      () => _error = abierto ? null : Textos.of(context).noSeAbrioWhatsapp,
    );
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _texto.text));
    if (mounted) setState(() => _copiado = true);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final telefono = widget.cliente.telefono;
    return Hoja(
      titulo: textos.mensajePara(widget.cliente.nombre),
      error: _error,
      pie: BotonDePie(texto: textos.abrirWhatsapp, alTocar: _abrir),
      contenido: [
        TextField(
          controller: _texto,
          minLines: 4,
          maxLines: 8,
          onChanged: (_) => setState(() => _copiado = false),
          decoration: InputDecoration(labelText: textos.mensaje),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: _copiar,
            child: Text(_copiado ? textos.copiado : textos.copiar),
          ),
        ),
        Text(
          telefonoDeWhatsapp(telefono) == null
              ? textos.telefonoNoSirve(telefono)
              : textos.mensajeAyuda(telefono),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}
