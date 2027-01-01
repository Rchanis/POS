import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../textos/textos.dart';
import 'errores.dart';

/// La cámara o la galería del dispositivo; las pruebas la reemplazan.
Future<Uint8List?> Function(ImageSource origen) pedirFoto = (origen) async {
  final archivo = await ImagePicker().pickImage(
    source: origen,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 80,
  );
  return archivo?.readAsBytes();
};

bool get hayCamara => ImagePicker().supportsImageSource(ImageSource.camera);

/// La [foto] elegida, y los botones para ponerla o quitarla.
class ElegirFoto extends StatelessWidget {
  const ElegirFoto({
    super.key,
    required this.foto,
    required this.alCambiar,
    required this.alFallar,
  });

  final Uint8List? foto;
  final ValueChanged<Uint8List?> alCambiar;
  final ValueChanged<Exception> alFallar;

  Future<void> _tomar(BuildContext context, ImageSource origen) async {
    try {
      final nueva = await pedirFoto(origen);
      if (nueva == null) return;
      revisarFoto(nueva);
      if (context.mounted) alCambiar(nueva);
    } on Exception catch (error) {
      if (context.mounted) alFallar(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (foto case final foto?) FotoEnPantalla(foto),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (foto != null)
              OutlinedButton(
                onPressed: () => alCambiar(null),
                child: Text(textos.quitarFoto),
              )
            else ...[
              if (hayCamara)
                OutlinedButton.icon(
                  onPressed: () => _tomar(context, ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(textos.tomarFoto),
                ),
              OutlinedButton.icon(
                onPressed: () => _tomar(context, ImageSource.gallery),
                icon: const Icon(Icons.image_outlined),
                label: Text(textos.elegirFoto),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// La foto de una línea: del dispositivo si falta subirla, o del servidor.
class FotoDeLinea extends StatefulWidget {
  FotoDeLinea({required this.caja, required this.id})
    : super(key: ValueKey(id));

  final Caja caja;
  final String id;

  @override
  State<FotoDeLinea> createState() => _FotoDeLineaState();
}

class _FotoDeLineaState extends State<FotoDeLinea> {
  late Future<Uint8List> _foto = _pedir();

  Future<Uint8List> _pedir() =>
      widget.caja.encargos.foto(widget.id)..ignore(); // lo muestra Cargado

  @override
  Widget build(BuildContext context) => Cargado(
    futuro: _foto,
    reintentar: () => setState(() {
      _foto = _pedir();
    }),
    construir: FotoEnPantalla.new,
  );
}

class FotoEnPantalla extends StatelessWidget {
  const FotoEnPantalla(this.datos, {super.key});

  final Uint8List datos;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          datos,
          height: 160,
          semanticLabel: textos.foto,
          errorBuilder: (_, _, _) => Text(textos.errorFotoInvalida),
        ),
      ),
    );
  }
}
