import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/caja.dart';
import '../caja/inventario.dart';
import '../formato.dart';
import '../textos/textos.dart';
import 'piezas.dart';

/// Lo que se escribe queda en el [borrador], que sobrevive a cambiar de pantalla.
class NuevaEntrada extends StatefulWidget {
  const NuevaEntrada({
    super.key,
    required this.caja,
    required this.datos,
    required this.borrador,
    required this.alGuardar,
    required this.alDescartar,
  });

  final Caja caja;
  final DatosDeEntradas datos;
  final BorradorDeEntrada borrador;

  /// Nulos mientras se guarda.
  final VoidCallback? alGuardar;
  final VoidCallback? alDescartar;

  @override
  State<NuevaEntrada> createState() => _NuevaEntradaState();
}

class _NuevaEntradaState extends State<NuevaEntrada> {
  static const _resultados = 6;

  final _busqueda = TextEditingController();

  BorradorDeEntrada get _borrador => widget.borrador;

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _borrador.fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (elegida != null && mounted) {
      setState(() => _borrador.fecha = elegida);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    final estilos = Theme.of(context).textTheme;
    return Bloqueable(
      bloqueado: widget.alGuardar == null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        textos.nuevaEntrada,
                        style: estilos.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: widget.alDescartar,
                      child: Text(textos.descartar),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _elegirFecha,
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text('${textos.fecha}: ${fecha(_borrador.fecha)}'),
                  ),
                ),
                const SizedBox(height: 14),
                ..._deQuien(textos, estilos),
                const SizedBox(height: 14),
                for (final linea in _borrador.lineas)
                  _linea(textos, estilos, linea),
                _buscador(textos),
                const SizedBox(height: 14),
                Campo(
                  etiqueta: textos.notaOpcional,
                  inicial: _borrador.nota,
                  alCambiar: (texto) => _borrador.nota = texto,
                ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              spacing: 10,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(textos.total, style: estilos.titleMedium),
                    Text(
                      quetzales(_borrador.total),
                      style: estilos.titleMedium,
                    ),
                  ],
                ),
                BotonDePie(
                  texto: textos.guardarEntrada,
                  alTocar: _borrador.completo ? widget.alGuardar : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Con Compras encendida se elige al Proveedor; apagada, es texto libre.
  List<Widget> _deQuien(Textos textos, TextTheme estilos) {
    if (!widget.caja.encendida(Funcion.compras)) {
      return [
        Campo(
          key: const ValueKey('de-quien'),
          etiqueta: textos.deQuienViene,
          inicial: _borrador.deQuien,
          alCambiar: (texto) => _borrador.deQuien = texto,
        ),
      ];
    }
    final proveedores = widget.datos.compras?.proveedores ?? [];
    return [
      Text(textos.deQuienViene, style: estilos.titleSmall),
      const SizedBox(height: 6),
      if (proveedores.isEmpty)
        Text(textos.deQuienVieneSinProveedores, style: estilos.bodyMedium),
      Opciones(
        opciones: [for (final p in proveedores) (p.id, p.nombre)],
        elegida: _borrador.proveedorId,
        // Tocar al elegido lo quita: es opcional.
        alElegir: (id) => setState(
          () => _borrador.proveedorId = id == _borrador.proveedorId ? null : id,
        ),
      ),
    ];
  }

  Widget _linea(Textos textos, TextTheme estilos, LineaDeBorrador linea) {
    final hay = widget.datos.existencias[linea.producto.id];
    final ultimo = widget.datos.compras
        ?.deProducto(linea.producto.id)
        .where((p) => p.proveedorId == _borrador.proveedorId)
        .firstOrNull;
    final ayuda = [
      textos.existenciasActuales(cantidad(hay?.cantidad ?? Decimal.zero)),
      if (hay?.costo case final costo?) textos.costoActual(quetzales(costo)),
    ].join(' · ');
    return Padding(
      key: ObjectKey(linea),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(linea.producto.nombre, style: estilos.titleSmall),
              ),
              IconButton(
                onPressed: () => setState(() => _borrador.lineas.remove(linea)),
                tooltip: textos.quitar,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(ayuda, style: estilos.bodyMedium),
          if (ultimo?.ultimoPrecio case final precio?)
            Text(
              textos.ultimoPrecioAqui(
                quetzales(precio),
                fecha(ultimo!.ultimoPrecioFecha!),
              ),
              style: estilos.bodyMedium,
            ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: Campo(
                  etiqueta: textos.cantidad,
                  inicial: linea.cantidad,
                  alCambiar: (texto) => setState(() => linea.cantidad = texto),
                  invalido:
                      linea.cantidad.trim() != '' &&
                      leerNumero(linea.cantidad, decimales: 3) == null,
                  numero: true,
                ),
              ),
              Expanded(
                child: Campo(
                  etiqueta: textos.costoCadaUno,
                  inicial: linea.costo,
                  alCambiar: (texto) => setState(() => linea.costo = texto),
                  invalido:
                      linea.costo.trim() != '' &&
                      leerNumero(linea.costo) == null,
                  numero: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buscador(Textos textos) {
    final buscado = paraBuscar(_busqueda.text);
    final encontrados = buscado == ''
        ? <Producto>[]
        : widget.caja.productos
              .where((p) => widget.caja.codigos.coincide(p, buscado))
              .take(_resultados)
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('buscar-producto'),
          controller: _busqueda,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: widget.caja.codigos.seVen
                ? textos.buscarProductoOCodigo
                : textos.buscarProducto,
            helperText: _borrador.lineas.isEmpty
                ? textos.entradaSinLineas
                : null,
          ),
        ),
        if (buscado != '' && encontrados.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(textos.productoNoEsta),
          ),
        for (final producto in encontrados)
          Fila(
            titulo: producto.nombre,
            alTocar: () => setState(() {
              _borrador.lineas.add(LineaDeBorrador(producto));
              _busqueda.clear();
            }),
          ),
      ],
    );
  }
}
