import 'package:material_ui/material_ui.dart';

import '../caja/caja.dart';
import '../tema.dart';
import '../textos/textos.dart';

/// Abre una [Hoja] encima de la pantalla. Se cierra sola si cambia el Usuario de la [caja].
Future<T?> abrirHoja<T>(BuildContext context, Caja caja, Widget hoja) =>
    showDialog<T>(
      context: context,
      barrierDismissible: false, // no perder lo escrito por un toque afuera
      builder: (_) => _MismoUsuario(caja: caja, child: hoja),
    );

class _MismoUsuario extends StatefulWidget {
  const _MismoUsuario({required this.caja, required this.child});

  final Caja caja;
  final Widget child;

  @override
  State<_MismoUsuario> createState() => _MismoUsuarioState();
}

class _MismoUsuarioState extends State<_MismoUsuario> {
  late final Object? _usuario;

  @override
  void initState() {
    super.initState();
    _usuario = widget.caja.usuario;
    widget.caja.addListener(_revisar);
  }

  void _revisar() {
    if (widget.caja.usuario == _usuario) return;
    widget.caja.removeListener(_revisar);
    Navigator.of(context).removeRoute(ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    widget.caja.removeListener(_revisar);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Al centro en computadora y abajo en celular, con título, contenido y un botón abajo.
class Hoja extends StatelessWidget {
  const Hoja({
    super.key,
    required this.titulo,
    required this.contenido,
    this.error,
    this.pie,
    this.ocupada = false,
  });

  final String titulo;
  final List<Widget> contenido;

  /// Por qué falló lo último que se intentó.
  final String? error;
  final Widget? pie;

  /// Está guardando: no se puede cerrar hasta saber si quedó.
  final bool ocupada;

  @override
  Widget build(BuildContext context) {
    final ancha = esComputadora(context);
    const redondo = Radius.circular(16);
    return PopScope(
      canPop: !ocupada,
      child: Padding(
        padding: MediaQuery.viewInsetsOf(context),
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: ancha ? Alignment.center : Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: ancha ? 520 : double.infinity,
              ),
              child: Padding(
                padding: EdgeInsets.only(top: 24, bottom: ancha ? 24 : 0),
                child: Material(
                  clipBehavior: Clip.antiAlias,
                  borderRadius: ancha
                      ? const BorderRadius.all(redondo)
                      : const BorderRadius.vertical(top: redondo),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                titulo,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            OutlinedButton(
                              onPressed: ocupada
                                  ? null
                                  : () => Navigator.pop(context),
                              child: Text(Textos.of(context).cerrar),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 14,
                            children: contenido,
                          ),
                        ),
                      ),
                      if (error case final error?) Franja(error, falla: true),
                      if (pie case final pie?) ...[
                        const Divider(),
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: pie,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso a todo lo ancho, con una acción opcional a la derecha.
class Franja extends StatelessWidget {
  const Franja(this.texto, {super.key, this.falla = false, this.accion});

  final String texto;
  final bool falla;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: falla ? fondoError : fondoAviso,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: TextStyle(
                color: falla ? Theme.of(context).colorScheme.error : textoAviso,
              ),
            ),
          ),
          ?accion,
        ],
      ),
    ),
  );
}

/// Un dato a la izquierda y su cifra a la derecha, o debajo si no caben juntos.
class Dato extends StatelessWidget {
  const Dato(this.nombre, this.valor, {super.key, this.grande = false});

  final String nombre;
  final String valor;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    final estilo = grande ? estilos.headlineSmall : estilos.bodyLarge;
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        children: [
          Text(nombre, style: estilo),
          Text(valor, style: estilo),
        ],
      ),
    );
  }
}
