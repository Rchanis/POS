import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'caja/caja.dart';
import 'pantallas/elegir_usuario.dart';
import 'pantallas/marco.dart';
import 'tema.dart';
import 'textos/textos.dart';

class App extends StatefulWidget {
  const App({super.key, required this.caja});

  final Caja caja;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final Timer _cadaMinuto;
  late final AppLifecycleListener _alVolver;

  @override
  void initState() {
    super.initState();
    _cadaMinuto = Timer.periodic(
      const Duration(minutes: 1),
      (_) => widget.caja.sincronizar(),
    );
    _alVolver = AppLifecycleListener(onResume: widget.caja.sincronizar);
  }

  @override
  void dispose() {
    _cadaMinuto.cancel();
    _alVolver.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'POS',
    theme: tema,
    debugShowCheckedModeBanner: false,
    localizationsDelegates: Textos.localizationsDelegates,
    supportedLocales: Textos.supportedLocales,
    home: ListenableBuilder(
      listenable: widget.caja,
      builder: (context, _) => widget.caja.usuario == null
          ? ElegirUsuario(caja: widget.caja)
          : Marco(caja: widget.caja),
    ),
  );
}
