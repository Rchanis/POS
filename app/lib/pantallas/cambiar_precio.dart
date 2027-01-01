import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/encargo.dart';
import '../caja/lista_de_compras.dart';
import '../caja/revision_de_precios.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'confirmar_precio.dart';
import 'errores.dart';
import 'hoja.dart';
import 'mensaje.dart';
import 'piezas.dart';

/// Decidir el precio al Cliente de una cosa de un Encargo. Solo el Dueño. Guardarlo pide conexión;
/// lo escrito se recuerda en el dispositivo aunque la app se cierre.
Future<void> cambiarPrecioAlCliente(
  BuildContext context,
  Caja caja,
  String encargoId,
  String lineaId,
) => abrirHoja<void>(
  context,
  caja,
  _CambiarPrecio(caja: caja, encargoId: encargoId, lineaId: lineaId),
);

/// "Gana Q38.00" o "Pierde Q20.00"; lo que todavía es una posibilidad, "Ganaría" o "Perdería".
String textoDeGanancia(
  Textos textos,
  Decimal ganancia, {
  bool posible = false,
}) {
  final texto = ganancia < Decimal.zero
      ? (posible ? textos.perderia : textos.pierde)
      : (posible ? textos.ganaria : textos.gana);
  return texto(quetzales(ganancia.abs()));
}

class _CambiarPrecio extends StatefulWidget {
  const _CambiarPrecio({
    required this.caja,
    required this.encargoId,
    required this.lineaId,
  });

  final Caja caja;
  final String encargoId;
  final String lineaId;

  @override
  State<_CambiarPrecio> createState() => _CambiarPrecioState();
}

class _CambiarPrecioState extends State<_CambiarPrecio> {
  late final _precio = TextEditingController();
  bool _guardando = false;
  String? _error;

  Caja get _caja => widget.caja;

  @override
  void initState() {
    super.initState();
    if (_actual() case (_, final linea)?) {
      _precio.text =
          _caja.encargos.propuesto(linea)?.precio.toStringAsFixed(2) ?? '';
    }
  }

  @override
  void dispose() {
    _precio.dispose();
    super.dispose();
  }

  /// Como están ahora en la Caja: el precio pudo cambiar con la hoja abierta.
  (Encargo, LineaDeEncargo)? _actual() {
    for (final e in _caja.encargos.lista) {
      if (e.id != widget.encargoId) continue;
      for (final l in e.lineas) {
        if (l.id == widget.lineaId) return (e, l);
      }
    }
    return null;
  }

  void _escribir(LineaDeEncargo linea) => setState(() {
    _error = null;
    _caja.encargos.proponer(linea, leerNumero(_precio.text));
  });

  Future<void> _guardar(LineaDeEncargo linea, Decimal precio) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await _caja.encargos.cambiarPrecio(widget.encargoId, linea, precio);
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      // Cambió o se cerró en otro lado: se baja cómo quedó.
      if (error is Rechazo) await _caja.sincronizar();
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = textoDeError(Textos.of(context), error);
        });
      }
    }
  }

  Future<void> _preguntar(
    Cliente cliente,
    LineaDeEncargo linea,
    Decimal precio,
  ) {
    final textos = Textos.of(context);
    final negocio = _caja.configuracion!.negocio;
    final (antes, ahora) = (quetzales(linea.precio), quetzales(precio));
    return abrirMensaje(
      context,
      _caja,
      cliente,
      linea.cantidad == Decimal.one
          ? textos.mensajePrecioDeUno(
              cliente.nombre,
              negocio,
              linea.descripcion,
              antes,
              ahora,
            )
          : textos.mensajePrecio(
              cliente.nombre,
              negocio,
              '${cantidad(linea.cantidad)} × ${linea.descripcion}',
              antes,
              ahora,
              quetzales((linea.cantidad * precio).round(scale: 2)),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _caja,
    builder: (context, _) {
      final textos = Textos.of(context);
      final actual = _caja.usuario == null ? null : _actual();
      if (actual == null || !actual.$2.estado.abierta) {
        return Hoja(
          titulo: textos.cambiarPrecio,
          contenido: [Franja(textos.errorLineaCerrada, falla: true)],
        );
      }
      return _hoja(textos, actual.$1, actual.$2);
    },
  );

  Widget _hoja(Textos textos, Encargo encargo, LineaDeEncargo linea) {
    final estilos = Theme.of(context).textTheme;
    final precio = leerNumero(_precio.text);
    final cambia = precio != null && precio != linea.precio;
    final propuesto = _caja.encargos.propuesto(linea);
    final cliente = _caja.encargos.cliente(encargo.clienteId);

    // Lo que costó en el Viaje o, si todavía no se sabe, lo confirmado con el Proveedor o el costo estimado.
    final enLista = _caja.compras.cosas
        .where((c) => c.cosa == cosaDeEncargo(encargo.id, linea.id))
        .firstOrNull;
    final pagado = enLista?.revision.pagado;
    final confirmado = enLista?.confirmado;
    final cuenta = Revision(
      cantidad: linea.cantidad,
      precioDeVenta: linea.precio,
      pagado: pagado ?? confirmado?.precio ?? linea.costoEstimado,
    );
    final porcentaje = _caja.encargos.porcentaje;
    final sugerido = cuenta.sugerido(porcentaje);
    final conEste = precio == null ? null : cuenta.gananciaCon(precio);

    return Hoja(
      titulo: textos.cambiarPrecio,
      error: _error,
      ocupada: _guardando,
      pie: BotonDePie(
        texto: textos.guardarPrecio,
        alTocar: cambia && !_guardando ? () => _guardar(linea, precio) : null,
      ),
      contenido: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              '${cantidad(linea.cantidad)} × ${linea.descripcion}',
              style: estilos.titleSmall,
            ),
            Text(textos.precioActual(quetzales(linea.precio))),
            if (pagado != null)
              Text(textos.costoCadaUnoEs(quetzales(pagado)))
            else if (confirmado != null)
              Text(textoDeConfirmado(textos, confirmado))
            else if (linea.costoEstimado case final costo?)
              Text(textos.costoEstimadoCadaUno(quetzales(costo))),
          ],
        ),
        if (propuesto != null && propuesto.sobre != linea.precio)
          Franja(
            textos.precioCambioMientras(
              quetzales(propuesto.sobre),
              quetzales(linea.precio),
            ),
          ),
        TextField(
          controller: _precio,
          enabled: !_guardando,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _escribir(linea),
          decoration: InputDecoration(
            labelText: textos.precioAlCliente,
            hintText: 'Q',
            errorText: _precio.text.trim().isEmpty || precio != null
                ? null
                : textos.numeroInvalido,
            helperText: sugerido == null
                ? null
                : textos.sugerido(quetzales(sugerido), '$porcentaje'),
          ),
        ),
        if (sugerido != null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: _guardando
                  ? null
                  : () {
                      _precio.text = sugerido.toStringAsFixed(2);
                      _escribir(linea);
                    },
              child: Text(textos.usarSugerido(quetzales(sugerido))),
            ),
          ),
        if (cuenta.ganancia case final ganancia?)
          Dato(textos.conElPrecioActual, textoDeGanancia(textos, ganancia)),
        if (conEste != null && cambia)
          Dato(textos.conEstePrecio, textoDeGanancia(textos, conEste)),
        if (cliente != null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: cambia && !_guardando
                  ? () => _preguntar(cliente, linea, precio)
                  : null,
              child: Text(textos.preguntarAlCliente),
            ),
          ),
        Text(textos.preguntarAyuda, style: estilos.bodyMedium),
      ],
    );
  }
}
