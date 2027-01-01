import 'dart:convert';
import 'dart:typed_data';

import 'package:decimal/decimal.dart';
import 'package:sqlite3/sqlite3.dart';

import 'anticipo.dart';
import 'api.dart';
import 'cola.dart';
import 'encargo.dart';
import 'id.dart';
import 'lista_de_compras.dart';
import 'revision_de_precios.dart';

/// Lo que la Caja guarda en el dispositivo para funcionar sin conexión (ADR 0002).
abstract interface class BaseLocal {
  List<Usuario> usuarios();
  void guardarUsuarios(List<Usuario> usuarios);

  /// La última que bajó, o nulo si nunca ha bajado.
  Configuracion? configuracion(String negocioId);
  void guardarConfiguracion(String negocioId, Configuracion configuracion);

  List<Producto> productos(String negocioId);
  void guardarProductos(String negocioId, List<Producto> productos);

  List<Cliente> clientes(String negocioId);
  void guardarClientes(String negocioId, List<Cliente> clientes);

  /// Una copia por Usuario: la del Dueño trae costos y la del Cajero no.
  List<Encargo> encargos(Usuario usuario);
  void guardarEncargos(Usuario usuario, List<Encargo> encargos);
  Decimal? porcentaje(Usuario usuario);
  void guardarPorcentaje(Usuario usuario, Decimal porcentaje);

  /// Por id de la línea del Encargo. Solo están en este dispositivo.
  Map<String, PrecioPropuesto> preciosPropuestos(Usuario usuario);
  void guardarPreciosPropuestos(
    Usuario usuario,
    Map<String, PrecioPropuesto> propuestos,
  );

  /// El id de este dispositivo; nace la primera vez que se pide.
  String dispositivo();

  /// Nulo: este dispositivo no es una Caja de ese Negocio.
  CajaRegistrada? caja(String negocioId);
  void guardarCaja(String negocioId, CajaRegistrada caja);

  /// Los cambios que se hagan dentro se guardan todos o ninguno, sin que otra ventana de la app se meta en medio.
  T juntos<T>(T Function() cambios);

  /// Trae precios de compra: solo se guarda para un Dueño. Nulo si nunca ha bajado.
  DatosDeLista? listaDeCompras(Usuario usuario);
  void guardarListaDeCompras(Usuario usuario, DatosDeLista datos);

  /// Lo hecho sin conexión, en el orden en que se hizo, con lo rechazado.
  List<OperacionPendiente> cola(String negocioId);

  /// La operación y sus fotos, todo o nada. Repetir el id no cambia nada.
  void encolar(OperacionPendiente operacion, Map<String, Uint8List> fotos);

  /// Con nulo se vuelve a subir.
  void rechazar(String id, String? codigo);

  /// Con sus fotos.
  void quitar(String id);
  Uint8List? fotoPorSubir(String id);

  void cerrar();
}

class BaseLocalSqlite implements BaseLocal {
  BaseLocalSqlite.enArchivo(String ruta) : this._(sqlite3.open(ruta));

  BaseLocalSqlite.enMemoria() : this._(sqlite3.openInMemory());

  BaseLocalSqlite._(this._base) {
    _base.execute('pragma busy_timeout = 5000');
    _base.execute(
      'create table if not exists copia (clave text primary key, datos text not null)',
    );
    _base.execute('''
      create table if not exists cola (
        orden integer primary key autoincrement,
        id text not null unique,
        negocio_id text not null,
        usuario text not null,
        tipo text not null,
        datos text not null,
        fotos text not null,
        rechazo text
      );
      create table if not exists foto_por_subir (
        id text primary key,
        operacion_id text not null,
        datos blob not null
      );
    ''');
  }

  final Database _base;

  @override
  List<Usuario> usuarios() => [
    for (final u in _leer('usuarios') as List? ?? [])
      Usuario.deJson(u as Map<String, dynamic>),
  ];

  @override
  void guardarUsuarios(List<Usuario> usuarios) =>
      _guardar('usuarios', [for (final u in usuarios) u.aJson()]);

  @override
  Configuracion? configuracion(String negocioId) =>
      switch (_leer('configuracion/$negocioId')) {
        final Map<String, dynamic> datos => Configuracion.deJson(datos),
        _ => null,
      };

  @override
  void guardarConfiguracion(String negocioId, Configuracion configuracion) =>
      _guardar('configuracion/$negocioId', configuracion.aJson());

  @override
  List<Producto> productos(String negocioId) => [
    for (final p in _leer('productos/$negocioId') as List? ?? [])
      Producto.deJson(p as Map<String, dynamic>),
  ];

  @override
  void guardarProductos(String negocioId, List<Producto> productos) =>
      _guardar('productos/$negocioId', [for (final p in productos) p.aJson()]);

  @override
  List<Cliente> clientes(String negocioId) => [
    for (final c in _leer('clientes/$negocioId') as List? ?? [])
      Cliente.deJson(c as Map<String, dynamic>),
  ];

  @override
  void guardarClientes(String negocioId, List<Cliente> clientes) =>
      _guardar('clientes/$negocioId', [for (final c in clientes) c.aJson()]);

  @override
  List<Encargo> encargos(Usuario usuario) => [
    for (final e in _leer('encargos/${usuario.id}') as List? ?? [])
      Encargo.deJson(e as Map<String, dynamic>),
  ];

  @override
  void guardarEncargos(Usuario usuario, List<Encargo> encargos) =>
      _guardar('encargos/${usuario.id}', [for (final e in encargos) e.aJson()]);

  @override
  Decimal? porcentaje(Usuario usuario) =>
      switch (_leer('porcentaje/${usuario.id}')) {
        final String texto => Decimal.parse(texto),
        _ => null,
      };

  @override
  void guardarPorcentaje(Usuario usuario, Decimal porcentaje) =>
      _guardar('porcentaje/${usuario.id}', '$porcentaje');

  @override
  Map<String, PrecioPropuesto> preciosPropuestos(Usuario usuario) =>
      switch (_leer('precios_propuestos/${usuario.id}')) {
        final Map<String, dynamic> datos => datos.map(
          (id, p) =>
              MapEntry(id, PrecioPropuesto.deJson(p as Map<String, dynamic>)),
        ),
        _ => {},
      };

  @override
  void guardarPreciosPropuestos(
    Usuario usuario,
    Map<String, PrecioPropuesto> propuestos,
  ) => _guardar(
    'precios_propuestos/${usuario.id}',
    propuestos.map((id, p) => MapEntry(id, p.aJson())),
  );

  @override
  String dispositivo() => juntos(() {
    final id = _leer('dispositivo') as String? ?? nuevoId();
    _guardar('dispositivo', id);
    return id;
  });

  @override
  CajaRegistrada? caja(String negocioId) => switch (_leer('caja/$negocioId')) {
    final Map<String, dynamic> datos => CajaRegistrada.deJson(datos),
    _ => null,
  };

  @override
  void guardarCaja(String negocioId, CajaRegistrada caja) =>
      _guardar('caja/$negocioId', caja.aJson());

  @override
  DatosDeLista? listaDeCompras(Usuario usuario) =>
      switch (_leer('lista_de_compras/${usuario.id}')) {
        final Map<String, dynamic> datos => DatosDeLista.deJson(datos),
        _ => null,
      };

  @override
  void guardarListaDeCompras(Usuario usuario, DatosDeLista datos) =>
      _guardar('lista_de_compras/${usuario.id}', datos.aJson());

  @override
  List<OperacionPendiente> cola(String negocioId) => [
    for (final fila in _base.select(
      'select * from cola where negocio_id = ? order by orden',
      [negocioId],
    ))
      OperacionPendiente(
        id: fila['id'] as String,
        usuario: Usuario.deJson(
          jsonDecode(fila['usuario'] as String) as Map<String, dynamic>,
        ),
        tipo: fila['tipo'] as String,
        datos: jsonDecode(fila['datos'] as String) as Map<String, dynamic>,
        fotos: (jsonDecode(fila['fotos'] as String) as List).cast(),
        rechazo: fila['rechazo'] as String?,
      ),
  ];

  @override
  void encolar(OperacionPendiente operacion, Map<String, Uint8List> fotos) =>
      juntos(() {
        _base.execute(
          'insert into cola (id, negocio_id, usuario, tipo, datos, fotos) '
          'values (?, ?, ?, ?, ?, ?) on conflict (id) do nothing',
          [
            operacion.id,
            operacion.usuario.negocioId,
            jsonEncode(operacion.usuario.aJson()),
            operacion.tipo,
            jsonEncode(operacion.datos),
            jsonEncode(operacion.fotos),
          ],
        );
        for (final MapEntry(key: id, value: datos) in fotos.entries) {
          _base.execute(
            'insert into foto_por_subir (id, operacion_id, datos) '
            'values (?, ?, ?) on conflict (id) do nothing',
            [id, operacion.id, datos],
          );
        }
      });

  @override
  void rechazar(String id, String? codigo) =>
      _base.execute('update cola set rechazo = ? where id = ?', [codigo, id]);

  @override
  void quitar(String id) => juntos(() {
    _base.execute('delete from foto_por_subir where operacion_id = ?', [id]);
    _base.execute('delete from cola where id = ?', [id]);
  });

  @override
  Uint8List? fotoPorSubir(String id) =>
      _base.select('select datos from foto_por_subir where id = ?', [
            id,
          ]).firstOrNull?['datos']
          as Uint8List?;

  @override
  T juntos<T>(T Function() cambios) {
    if (!_base.autocommit) return cambios(); // ya va dentro de otro
    _base.execute('begin immediate');
    try {
      final resultado = cambios();
      _base.execute('commit');
      return resultado;
    } on Object {
      _base.execute('rollback');
      rethrow;
    }
  }

  @override
  void cerrar() => _base.close();

  Object? _leer(String clave) {
    final filas = _base.select('select datos from copia where clave = ?', [
      clave,
    ]);
    return filas.isEmpty ? null : jsonDecode(filas.first['datos'] as String);
  }

  void _guardar(String clave, Object datos) => _base.execute(
    'insert into copia (clave, datos) values (?, ?) '
    'on conflict (clave) do update set datos = excluded.datos',
    [clave, jsonEncode(datos)],
  );
}
