import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../caja/diseno_caja.dart';
import '../catalogo/producto.dart';
import '../formato.dart';
import '../l10n/textos.dart';

/// Los Productos de la Caja según su Diseño: Botones con foto (con filtro por Categoría) o Lista con buscador.
class CatalogoCaja extends StatefulWidget {
  const CatalogoCaja({
    super.key,
    required this.diseno,
    required this.productos,
    required this.categorias,
    required this.alTocar,
    required this.alBuscar,
    required this.alEscanear,
  });

  final DisenoCaja diseno;
  final List<Producto> productos;
  final List<Categoria> categorias;
  final void Function(Producto) alTocar;
  final void Function(String) alBuscar;

  /// El lector de código de barras escribe el código y manda Enter.
  final Future<void> Function(String) alEscanear;

  @override
  State<CatalogoCaja> createState() => _CatalogoCajaState();
}

class _CatalogoCajaState extends State<CatalogoCaja> {
  String? _categoria;
  final _busqueda = TextEditingController();
  final _foco = FocusNode();

  @override
  void dispose() {
    _busqueda.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _alEnviar(String texto) async {
    if (texto.trim().isEmpty) return;
    _busqueda.clear();
    widget.alBuscar('');
    await widget.alEscanear(texto);
    _foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final buscador = Padding(
      padding: const EdgeInsets.all(8),
      child: TextField(
        key: const Key('buscador'),
        controller: _busqueda,
        focusNode: _foco,
        autofocus: true,
        decoration: InputDecoration(prefixIcon: const Icon(Icons.qr_code_scanner), hintText: t.buscarOEscanear),
        onChanged: widget.alBuscar,
        onSubmitted: _alEnviar,
      ),
    );
    if (widget.diseno.tipo == TipoDiseno.lista) {
      return Column(children: [
        buscador,
        Expanded(
          child: ListView(children: [
            for (final p in widget.productos)
              ListTile(
                title: Text(p.nombre),
                subtitle: widget.diseno.mostrarExistencias && p.llevaExistencias ? Text(p.existenciasComoTexto) : null,
                trailing: p.precio == null ? null : Text(formatoQuetzales(p.precio!)),
                onTap: () => widget.alTocar(p),
              ),
          ]),
        ),
      ]);
    }
    final visibles = DisenoCaja.deCategoria(widget.diseno.ordenar(widget.productos), _categoria);
    return Column(children: [
      buscador,
      if (widget.categorias.isNotEmpty)
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
            for (final (id, nombre) in [(null, t.todas), for (final c in widget.categorias) (c.id, c.nombre)])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(nombre),
                  selected: _categoria == id,
                  onSelected: (_) => setState(() => _categoria = id),
                ),
              ),
          ]),
        ),
      Expanded(
        child: GridView.extent(
          maxCrossAxisExtent: widget.diseno.anchoBoton,
          padding: const EdgeInsets.all(8),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [for (final p in visibles) BotonProducto(producto: p, alTocar: () => widget.alTocar(p))],
        ),
      ),
    ]);
  }
}

/// Un botón del Diseño Botones con foto: la foto si hay, si no el color elegido.
class BotonProducto extends StatelessWidget {
  const BotonProducto({super.key, required this.producto, required this.alTocar});

  final Producto producto;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final fondo = colorDeTexto(producto.color) ?? esquema.secondaryContainer;
    final texto = ThemeData.estimateBrightnessForColor(fondo) == Brightness.dark ? Colors.white : Colors.black;
    final foto = producto.foto;
    return Material(
      color: fondo,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (foto != null)
            Expanded(child: Image.memory(base64Decode(foto), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Column(children: [
              Text(producto.nombre, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: texto)),
              if (producto.precio != null)
                Text(formatoQuetzales(producto.precio!), style: TextStyle(color: texto, fontWeight: FontWeight.bold)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// "#E53935" → Color; null si no se entiende.
Color? colorDeTexto(String? texto) {
  if (texto == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(texto)) return null;
  return Color(0xFF000000 | int.parse(texto.substring(1), radix: 16));
}

/// Los colores que el Dueño puede elegir para un botón.
const coloresDeBoton = ['#E53935', '#FB8C00', '#FDD835', '#43A047', '#1E88E5', '#8E24AA', '#6D4C41', '#546E7A'];
