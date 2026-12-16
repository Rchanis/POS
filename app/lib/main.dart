import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'api/api_http.dart';
import 'aplicacion.dart';
import 'caja/fotos.dart';
import 'l10n/textos.dart';
import 'local/base_local_sqlite.dart';
import 'pantallas/entrar.dart';
import 'pantallas/guia.dart';
import 'pantallas/inicio.dart';

/// La dirección de la API se pasa al compilar: --dart-define=POS_API=http://10.0.2.2:5137
const direccionApi = String.fromEnvironment('POS_API', defaultValue: 'http://localhost:5137');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es_GT');
  final carpeta = await getApplicationSupportDirectory();
  final aplicacion = Aplicacion(
    api: ApiHttp(Uri.parse(direccionApi)),
    base: BaseLocalSqlite.abrir('${carpeta.path}/pos.db'),
    fotos: FotosEnArchivos(carpeta.path),
  );
  await aplicacion.arrancar();
  runApp(PosApp(aplicacion: aplicacion));
}

class PosApp extends StatelessWidget {
  const PosApp({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => Textos.of(context).nombreApp,
      locale: const Locale('es'),
      supportedLocales: Textos.supportedLocales,
      localizationsDelegates: Textos.localizationsDelegates,
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      home: ListenableBuilder(
        listenable: aplicacion,
        builder: (context, _) => aplicacion.sesion == null
            ? PantallaEntrar(aplicacion: aplicacion)
            : aplicacion.enGuia
                ? PantallaGuia(aplicacion: aplicacion)
                : PantallaInicio(aplicacion: aplicacion),
      ),
    );
  }
}
