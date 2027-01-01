import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../textos/textos.dart';
import 'errores.dart';

/// Solo desarrollo: se entra sin contraseña, eligiendo al Usuario.
class ElegirUsuario extends StatefulWidget {
  const ElegirUsuario({super.key, required this.caja});

  final Caja caja;

  @override
  State<ElegirUsuario> createState() => _ElegirUsuarioState();
}

class _ElegirUsuarioState extends State<ElegirUsuario> {
  late Future<List<Usuario>> _usuarios = widget.caja.usuarios()
    ..ignore(); // lo muestra Cargado

  Future<void> _entrar(Usuario usuario) async {
    try {
      await widget.caja.entrar(usuario);
    } on Exception catch (error) {
      if (mounted) avisarError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(14),
              children: [
                Text(textos.elegirUsuario, style: estilos.headlineSmall),
                const SizedBox(height: 6),
                Text(textos.soloDesarrollo, style: estilos.bodyMedium),
                const SizedBox(height: 16),
                Cargado(
                  futuro: _usuarios,
                  reintentar: () => setState(() {
                    _usuarios = widget.caja.usuarios()
                      ..ignore(); // lo muestra Cargado
                  }),
                  construir: (usuarios) => Column(
                    spacing: 8,
                    children: [
                      for (final usuario in usuarios)
                        ListTile(
                          onTap: () => _entrar(usuario),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          title: Text(usuario.nombre),
                          subtitle: Text(nombreDelRol(textos, usuario.rol)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String nombreDelRol(Textos textos, Rol rol) => switch (rol) {
  Rol.dueno => textos.rolDueno,
  Rol.cajero => textos.rolCajero,
};
