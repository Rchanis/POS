# Prototipo: dar de alta un producto con conversión

Type: prototype
Status: resolved
Blocked by: 02

## Question

¿Cómo debe verse y comportarse la pantalla para crear un Producto con Unidad de medida y conversión, de modo que un ferretero la entienda sin ayuda? Prototipo rápido para reaccionar, con al menos tres casos: tubo por metro, carne por libra y un refresco por pieza.

## Answer

Resuelto con Raul (2026-12-15) sobre un prototipo de tres variantes. Prototipo (desechable): `prototypes/alta-producto-prototype.html` en la rama `prototype/alta-producto`; se abre con doble clic y se cambia de variante con la barra de abajo o `#a`, `#b`, `#c`.

1. **Dos pantallas para lo mismo**:
   - **Primer ingreso: asistente paso a paso** (variante B). Siete pasos cortos que usan el nombre del Producto en cada pregunta: (1) ¿qué producto va a agregar? (nombre o código escaneado); (2) ¿cómo vende *Tubo PVC*? con botones de las unidades que más usa el Negocio y la sugerida ya marcada; (3) ¿también lo vende de otra forma? con solo las Presentaciones que aplican a esa Unidad base (metro: la pieza entera, el rollo, por pie; libra: por kilo, por onza, el quintal, la caja; pieza: el fardo, la caja, la docena), y pregunta "¿cuántos metros trae la pieza?" solo cuando no hay conversión estándar; (4) precios de todas las formas en una pantalla; (5) ¿cómo le llega del proveedor? (suelto o en una de sus Presentaciones o en cajas: define la Unidad de almacén) y cuánto le cuesta esa unidad; (6) ¿cuánto tiene ahora?; (7) resumen en frases.
   - **Editar después: frases con vista de caja** (variante C). "Vendo *Tubo PVC* por *metro* a Q*12* el metro", "También vendo por *pieza*, que trae *6* metros, a Q*66*", "Lo guardo en *pieza* de *6* metros", con abajo los botones tal como los verá el Cajero.
   - El formulario único (variante A) se descarta.
2. **Obligatorio para guardar**: solo nombre, Unidad base y precio. Costo, código, categoría, Presentaciones, Unidad de almacén y Existencias iniciales son opcionales.
3. **Precio de una Presentación distinto al calculado**: se permite y se muestra un aviso suave al lado ("al precio normal serían Q72"), sin bloquear.
4. **Existencias al dar de alta**: campo opcional "¿cuánto tiene ahora?" en la Unidad de almacén más la Unidad base ("7 piezas y 3.5 metros"), que se registra como Entrada inicial.
5. **Costo**: se pregunta por la unidad en que llega del proveedor ("¿cuánto le cuesta la pieza?", Q51) y el sistema calcula el Costo por Unidad base (Q8.50/m). Si llega suelto, se pregunta por Unidad base.
6. **Quintal**: se agrega a las unidades predefinidas del ticket 02, con conversión fija 1 quintal = 100 lb.
7. **Unidad sugerida**: el sistema adivina la Unidad base por palabras del nombre (tubo → metro, carne → libra, pintura → galón) y, más adelante, por lo que ese Negocio ya dio de alta. Siempre es una sugerencia que se cambia con un toque.
