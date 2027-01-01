import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'caja/api_http.dart';
import 'caja/base_local.dart';
import 'caja/caja.dart';

const _servidor = String.fromEnvironment(
  'POS_API',
  defaultValue: 'http://127.0.0.1:5080',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final carpeta = await getApplicationSupportDirectory();
  runApp(
    App(
      caja: Caja(
        api: ApiHttp(Uri.parse(_servidor)),
        base: BaseLocalSqlite.enArchivo(p.join(carpeta.path, 'caja.db')),
      ),
    ),
  );
}
