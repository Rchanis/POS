import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../tema.dart';
import '../textos/textos.dart';
import 'cancelar_encargo.dart';
import 'compras.dart';
import 'configuracion.dart';
import 'elegir_usuario.dart';
import 'encargos.dart';
import 'entradas.dart';
import 'hoja.dart';
import 'inicio.dart';
import 'lista_de_compras.dart';
import 'turno.dart';
import 'vender.dart';

enum _Pantalla { inicio, buscar, encargos, entradas, compras, configuracion }

/// Barra oscura con el menú arriba en computadora y abajo en celular.
class Marco extends StatefulWidget {
  const Marco({super.key, required this.caja});

  final Caja caja;

  @override
  State<Marco> createState() => _MarcoState();
}

class _MarcoState extends State<Marco> {
  _Pantalla _elegida = _Pantalla.inicio;

  /// El Encargo que se abre al llegar desde otra pantalla.
  String? _encargoPorAbrir;

  Caja get _caja => widget.caja;

  /// El único lugar que decide qué pantallas hay para este Usuario y este Negocio.
  bool _hay(_Pantalla pantalla) => switch (pantalla) {
    _Pantalla.inicio || _Pantalla.buscar => true,
    _Pantalla.encargos => _caja.encendida(Funcion.encargos),
    _Pantalla.entradas => _caja.usuario!.esDueno,
    _Pantalla.compras =>
      _caja.encendida(Funcion.compras) && _caja.usuario!.esDueno,
    _Pantalla.configuracion => _caja.usuario!.esDueno,
  };

  String _nombre(Textos textos, _Pantalla pantalla) => switch (pantalla) {
    _Pantalla.inicio => textos.inicio,
    _Pantalla.buscar => textos.buscar,
    _Pantalla.encargos => textos.encargos,
    _Pantalla.entradas => textos.entradas,
    _Pantalla.compras => textos.compras,
    _Pantalla.configuracion => textos.configuracion,
  };

  void _abrirEncargo(String id) => setState(() {
    _encargoPorAbrir = id;
    _elegida = _Pantalla.encargos;
  });

  Widget _contenido(_Pantalla pantalla) => switch (pantalla) {
    _Pantalla.inicio => Inicio(caja: _caja, alAbrirEncargo: _abrirEncargo),
    _Pantalla.buscar => Vender(caja: _caja, alAnotar: _abrirEncargo),
    _Pantalla.encargos => Encargos(caja: _caja, elegido: _encargoPorAbrir),
    _Pantalla.entradas => Entradas(caja: _caja),
    _Pantalla.compras => Compras(
      caja: _caja,
      alLlegar: () => setState(() => _elegida = _Pantalla.inicio),
    ),
    _Pantalla.configuracion => PantallaConfiguracion(caja: _caja),
  };

  @override
  Widget build(BuildContext context) {
    if (!_hay(_elegida)) _elegida = _Pantalla.inicio;
    final textos = Textos.of(context);
    final ancha = esComputadora(context);
    // Configuración va siempre arriba, aparte del menú.
    final menu = [
      for (final p in _Pantalla.values)
        if (p != _Pantalla.configuracion && _hay(p)) p,
    ];
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: colorBarra,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                child: Row(
                  spacing: 4,
                  children: [
                    Expanded(
                      child: Row(
                        spacing: 4,
                        children: [
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text(
                                _caja.configuracion!.negocio,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),

                          if (ancha) ...[
                            for (final p in menu) _boton(textos, p),
                            if (_hay(_Pantalla.configuracion)) ...[
                              const SizedBox(width: 10),
                              _boton(
                                textos,
                                _Pantalla.configuracion,
                                borde: true,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    if (!ancha && _hay(_Pantalla.configuracion))
                      _boton(textos, _Pantalla.configuracion, borde: true),
                    _usuario(textos, ancha),
                  ],
                ),
              ),
            ),
          ),
          if (_caja.sinConexion)
            ColoredBox(
              color: fondoAviso,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  textos.sinConexion,
                  style: const TextStyle(color: textoAviso),
                ),
              ),
            ),
          if (_caja.encargos.rechazados.length case final cuantos
              when cuantos > 0)
            Franja(
              textos.encargosNoSubieron(cuantos),
              falla: true,
              accion: TextButton(
                onPressed: () => abrirHoja<void>(
                  context,
                  _caja,
                  EncargosRechazados(caja: _caja),
                ),
                child: Text(textos.ver),
              ),
            ),
          if (_caja.turnos.fallidas.length case final cuantas when cuantas > 0)
            Franja(
              textos.movimientosNoSubieron(cuantas),
              falla: true,
              accion: TextButton(
                onPressed: () => abrirHoja<void>(
                  context,
                  _caja,
                  MovimientosFallidos(caja: _caja),
                ),
                child: Text(textos.ver),
              ),
            ),
          CambiosNoHechos(caja: _caja),
          if (_caja.compras.rechazados.length +
                  _caja.compras.dinero.gastosFallidos.length
              case final cuantos when cuantos > 0)
            Franja(
              textos.comprasNoSubieron(cuantos),
              falla: true,
              accion: TextButton(
                onPressed: () => abrirHoja<void>(
                  context,
                  _caja,
                  ComprasRechazadas(caja: _caja),
                ),
                child: Text(textos.ver),
              ),
            ),
          Expanded(child: _contenido(_elegida)),
        ],
      ),
      bottomNavigationBar: ancha
          ? null
          : ColoredBox(
              color: colorBarra,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      for (final p in menu) Expanded(child: _boton(textos, p)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _boton(Textos textos, _Pantalla pantalla, {bool borde = false}) {
    final actual = pantalla == _elegida;
    return Semantics(
      selected: actual,
      child: TextButton(
        onPressed: () => setState(() {
          _elegida = pantalla;
          _encargoPorAbrir = null;
        }),
        style: TextButton.styleFrom(
          foregroundColor: actual ? colorBarra : Colors.white,
          backgroundColor: actual ? Colors.white : null,
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.symmetric(
            horizontal: esComputadora(context) || borde ? 12 : 4,
          ),
          textStyle: TextStyle(
            fontSize: 16,
            fontWeight: actual ? FontWeight.w600 : FontWeight.w400,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: borde
                ? const BorderSide(color: Color(0x40ffffff))
                : BorderSide.none,
          ),
        ),
        // En celular, con todo encendido, los nombres no caben a su tamaño.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_nombre(textos, pantalla), maxLines: 1),
        ),
      ),
    );
  }

  Widget _usuario(Textos textos, bool ancha) {
    final usuario = _caja.usuario!;
    return Tooltip(
      message: textos.cambiarUsuario,
      child: TextButton.icon(
        onPressed: _caja.salir,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 44),
        ),
        icon: const Icon(Icons.person_outline),
        label: Text(
          ancha
              ? '${usuario.nombre} · ${nombreDelRol(textos, usuario.rol)}'
              : usuario.nombre,
        ),
      ),
    );
  }
}
