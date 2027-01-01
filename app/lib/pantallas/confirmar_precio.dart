import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../caja/lista_de_compras.dart';
import '../caja/precio_confirmado.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'codigo_del_proveedor.dart';
import 'errores.dart';
import 'hoja.dart';
import 'mensaje.dart';
import 'piezas.dart';

/// "hoy" o "el 30/12/2026", con el precio.
String textoDeConfirmado(Textos textos, PrecioConfirmado confirmado) {
  final dia = fecha(confirmado.en);
  final precio = quetzales(confirmado.precio);
  return dia == fecha(DateTime.now())
      ? textos.confirmadoHoy(precio)
      : textos.confirmadoEl(dia, precio);
}

/// Abre en el navegador la página del [proveedor] con ese código. La app no la consulta: la persona lee el precio.
/// Nada si el Proveedor no tiene dirección.
class BuscarCodigo extends StatefulWidget {
  const BuscarCodigo({
    super.key,
    required this.proveedor,
    required this.codigo,
  });

  final Proveedor? proveedor;
  final String codigo;

  @override
  State<BuscarCodigo> createState() => _BuscarCodigoState();
}

class _BuscarCodigoState extends State<BuscarCodigo> {
  bool _noSeAbrio = false;

  Future<void> _abrir(Uri enlace) async {
    final abierto = await abrirFuera(enlace);
    if (mounted) setState(() => _noSeAbrio = !abierto);
  }

  @override
  Widget build(BuildContext context) {
    final enlace = enlaceDeBusqueda(widget.proveedor?.busqueda, widget.codigo);
    if (enlace == null) return const SizedBox.shrink();
    final textos = Textos.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
          onPressed: () => _abrir(enlace),
          child: Text(textos.buscarEn(widget.proveedor!.nombre)),
        ),
        // Aquí mismo: una hoja taparía un aviso abajo.
        if (_noSeAbrio) Text(textos.noSeAbrioNavegador),
      ],
    );
  }
}

/// El código de una cosa en un Proveedor, el botón para buscarlo y el precio confirmado que se usa. Lo que no hay no
/// sale.
class CodigoYPrecio extends StatelessWidget {
  const CodigoYPrecio({
    super.key,
    required this.caja,
    required this.cosa,
    required this.proveedorId,
    this.conNombre = false,
  });

  final Caja caja;
  final Cosa cosa;
  final String? proveedorId;

  /// Alrededor no se dice de qué Proveedor es el código.
  final bool conNombre;

  @override
  Widget build(BuildContext context) {
    final proveedor = caja.codigos.proveedor(proveedorId ?? '');
    if (proveedor == null) return const SizedBox.shrink();
    final codigo = caja.codigos.en(cosa, proveedor.id);
    final confirmado = caja.confirmados.vigente(cosa, proveedor.id);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (codigo != null) ...[
          CodigoDelProveedor(codigo, proveedor: conNombre ? proveedor : null),
          BuscarCodigo(
            key: ValueKey((proveedor.id, codigo)),
            proveedor: proveedor,
            codigo: codigo,
          ),
        ],
        if (confirmado != null)
          Text(
            textoDeConfirmado(Textos.of(context), confirmado),
            style: Theme.of(context).textTheme.titleSmall,
          ),
      ],
    );
  }
}

/// El precio que la persona vio, sin comprar todavía. Pide conexión.
class ConfirmarPrecio extends StatefulWidget {
  const ConfirmarPrecio({
    super.key,
    required this.caja,
    required this.cosa,
    required this.proveedor,
  });

  final Caja caja;
  final Cosa cosa;
  final Proveedor proveedor;

  @override
  State<ConfirmarPrecio> createState() => _ConfirmarPrecioState();
}

class _ConfirmarPrecioState extends State<ConfirmarPrecio> {
  String _escrito = '';
  bool _guardando = false;
  String? _error;

  Future<void> _confirmar(Decimal precio) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.caja.confirmados.confirmar(
        widget.cosa,
        widget.proveedor.id,
        precio,
      );
      if (mounted) Navigator.pop(context);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = textoDeError(Textos.of(context), error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final precio = leerNumero(_escrito);
    return Hoja(
      titulo: textos.confirmarPrecioEn(widget.proveedor.nombre),
      ocupada: _guardando,
      error: _error,
      pie: BotonDePie(
        texto: textos.confirmarPrecio,
        alTocar: precio == null || _guardando ? null : () => _confirmar(precio),
      ),
      contenido: [
        CodigoYPrecio(
          caja: widget.caja,
          cosa: widget.cosa,
          proveedorId: widget.proveedor.id,
        ),
        Campo(
          etiqueta: textos.precioQueVio,
          inicial: '',
          numero: true,
          invalido: _escrito.trim().isNotEmpty && precio == null,
          alCambiar: (texto) => setState(() => _escrito = texto),
        ),
        Text(
          textos.confirmarPrecioAyuda,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

/// La dirección de búsqueda de un Proveedor, con la de PriceSmart propuesta si por su [nombre] lo es. Proponerla no la
/// guarda: la persona decide.
class CampoDeBusqueda extends StatefulWidget {
  const CampoDeBusqueda({
    super.key,
    required this.nombre,
    required this.inicial,
    required this.alCambiar,
  });

  final String nombre;
  final String inicial;
  final ValueChanged<String> alCambiar;

  @override
  State<CampoDeBusqueda> createState() => _CampoDeBusquedaState();
}

class _CampoDeBusquedaState extends State<CampoDeBusqueda> {
  late final _escrita = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _escrita.dispose();
    super.dispose();
  }

  void _cambiar() {
    widget.alCambiar(_escrita.text);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilo = Theme.of(context).textTheme.bodyMedium;
    final escrita = _escrita.text.trim();
    final propuesta = escrita.isEmpty ? busquedaPropuesta(widget.nombre) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        TextField(
          controller: _escrita,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          minLines: 1,
          maxLines: 3,
          onChanged: (_) => _cambiar(),
          decoration: InputDecoration(
            labelText: textos.busquedaOpcional,
            errorMaxLines: 3,
            errorText: escrita.isEmpty || busquedaValida(escrita)
                ? null
                : textos.errorBusquedaInvalida(marcaDeCodigo),
          ),
        ),
        Text(textos.busquedaAyuda(marcaDeCodigo), style: estilo),
        if (propuesta != null) ...[
          Text(textos.busquedaPropuesta(propuesta), style: estilo),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: () {
              _escrita.text = propuesta;
              _cambiar();
            },
            child: Text(textos.usarBusqueda),
          ),
        ],
      ],
    );
  }
}
