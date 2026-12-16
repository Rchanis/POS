import 'package:flutter_test/flutter_test.dart';
import 'package:pos/local/base_local.dart';
import 'package:pos/local/base_local_en_memoria.dart';
import 'package:pos/local/base_local_sqlite.dart';

/// La misma batería corre contra cada versión de la base local (ADR 0002).
void main() {
  final versiones = <String, BaseLocal Function()>{
    'en memoria': BaseLocalEnMemoria.new,
    'SQLite': () => BaseLocalSqlite.abrir(':memory:'),
  };

  for (final MapEntry(key: nombre, value: crear) in versiones.entries) {
    group('Base local $nombre', () {
      test('guarda, lee y borra un documento', () async {
        final base = crear();
        await base.guardar('productos', 'p1', {'nombre': 'Tubo PVC', 'precio': 1200});

        expect(await base.leer('productos', 'p1'), {'nombre': 'Tubo PVC', 'precio': 1200});
        expect(await base.leer('productos', 'p2'), isNull);

        await base.borrar('productos', 'p1');
        expect(await base.leer('productos', 'p1'), isNull);
      });

      test('lista una colección en el orden en que se creó, aunque se actualice', () async {
        final base = crear();
        await base.guardar('cola', 'a', {'n': 1});
        await base.guardar('cola', 'b', {'n': 2});
        await base.guardar('cola', 'a', {'n': 3});

        expect(await base.todos('cola'), [
          {'n': 3},
          {'n': 2},
        ]);
        expect(await base.todos('otra'), isEmpty);
      });

      test('borrarTodo deja la Caja vacía', () async {
        final base = crear();
        await base.escribir([const Guardar('a', '1', {}), const Guardar('b', '1', {})]);

        await base.borrarTodo();

        expect(await base.todos('a'), isEmpty);
        expect(await base.todos('b'), isEmpty);
      });
    });
  }
}
