import 'package:material_ui/material_ui.dart';

import '../caja/api_inventario.dart';
import '../caja/caja.dart';
import '../formato.dart';
import '../textos/textos.dart';

/// Opciones en botones redondos; la elegida va oscura.
class Opciones<T> extends StatelessWidget {
  const Opciones({
    super.key,
    required this.opciones,
    this.elegida,
    required this.alElegir,
  });

  final List<(T, String)> opciones;
  final T? elegida;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (valor, nombre) in opciones)
          Semantics(
            selected: valor == elegida,
            child: OutlinedButton(
              onPressed: () => alElegir(valor),
              style: OutlinedButton.styleFrom(
                foregroundColor: valor == elegida
                    ? colores.surface
                    : colores.onSurface,
                backgroundColor: valor == elegida ? colores.onSurface : null,
                side: BorderSide(color: colores.outlineVariant),
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: const StadiumBorder(),
              ),
              child: Text(nombre),
            ),
          ),
      ],
    );
  }
}

/// Una fila que se puede tocar, con algo a la derecha.
class Fila extends StatelessWidget {
  const Fila({
    super.key,
    required this.titulo,
    this.detalle = '',
    this.derecha,
    this.elegida = false,
    this.alTocar,
  });

  final String titulo;
  final String detalle;
  final Widget? derecha;
  final bool elegida;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      children: [
        Material(
          type: MaterialType.transparency, // el panel tiene su propio color
          child: ListTile(
            onTap: alTocar,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            selected: elegida,
            selectedColor: tema.colorScheme.onSurface,
            selectedTileColor: tema.colorScheme.primary.withValues(alpha: 0.08),
            title: Text(titulo, style: tema.textTheme.titleSmall),
            subtitle: detalle.isEmpty
                ? null
                : Text(detalle, style: tema.textTheme.bodyMedium),
            trailing: derecha,
          ),
        ),
        const Divider(),
      ],
    );
  }
}

/// Texto que se escribe; [invalido] lo dice debajo.
class Campo extends StatelessWidget {
  const Campo({
    super.key,
    required this.etiqueta,
    required this.inicial,
    required this.alCambiar,
    this.invalido = false,
    this.numero = false,
  });

  final String etiqueta;
  final String inicial;
  final ValueChanged<String> alCambiar;
  final bool invalido;
  final bool numero;

  @override
  Widget build(BuildContext context) => TextFormField(
    initialValue: inicial,
    onChanged: alCambiar,
    keyboardType: numero
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    decoration: InputDecoration(
      labelText: etiqueta,
      errorText: invalido ? Textos.of(context).numeroInvalido : null,
    ),
  );
}

/// El botón principal de abajo del panel.
class BotonDePie extends StatelessWidget {
  const BotonDePie({super.key, required this.texto, required this.alTocar});

  final String texto;

  /// Nulo: no se puede tocar.
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: alTocar,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    ),
    child: Text(texto),
  );
}

/// El nombre de un Producto del catálogo que tiene la Caja.
String nombreDelProducto(Textos textos, Caja caja, String productoId) =>
    caja.productos.where((p) => p.id == productoId).firstOrNull?.nombre ??
    textos.productoSinBajar;

/// Dice abajo de la pantalla que algo salió bien.
void avisar(BuildContext context, String texto) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

/// Mientras se guarda, lo de adentro no se toca ni se escribe.
class Bloqueable extends StatelessWidget {
  const Bloqueable({super.key, required this.bloqueado, required this.child});

  final bool bloqueado;
  final Widget child;

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: bloqueado,
    child: ExcludeFocus(excluding: bloqueado, child: child),
  );
}

/// El último precio en un Proveedor y de qué día es.
class UltimoPrecio extends StatelessWidget {
  const UltimoPrecio(this.de, {super.key});

  final ProveedorDeProducto de;

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    final (precio, dia) = (de.ultimoPrecio, de.ultimoPrecioFecha);
    if (precio == null || dia == null) {
      return Text(Textos.of(context).sinPrecio, style: estilos.bodyMedium);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(quetzales(precio), style: estilos.titleSmall),
        Text(fecha(dia), style: estilos.bodyMedium),
      ],
    );
  }
}

/// Una cosa que se enciende y se apaga.
class Interruptor extends StatelessWidget {
  const Interruptor({
    super.key,
    required this.nombre,
    required this.encendido,
    required this.alCambiar,
  });

  final String nombre;
  final bool encendido;

  /// Nulo: no se puede cambiar.
  final ValueChanged<bool>? alCambiar;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Text(nombre, style: Theme.of(context).textTheme.titleSmall),
        ),
        Switch(
          value: encendido,
          activeTrackColor: Theme.of(context).colorScheme.tertiary,
          onChanged: alCambiar,
        ),
      ],
    ),
  );
}
