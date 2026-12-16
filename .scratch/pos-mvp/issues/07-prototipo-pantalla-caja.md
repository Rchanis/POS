# Prototipo: pantalla de caja y opciones de diseño

Type: prototype
Status: resolved
Blocked by: 02

## Question

¿Cómo se ve la pantalla de caja en celular, tablet y computadora, y qué opciones de diseño puede elegir cada Negocio (por ejemplo, cuadrícula de botones con foto para comida, lista con búsqueda y escáner para ferretería, teclado numérico para Cantidades con decimales)? ¿Cuántos diseños predefinidos hay y qué se puede ajustar dentro de cada uno sin perder la sencillez? Prototipo rápido para reaccionar.

## Answer

Resuelto con Raul (15/12/2026) sobre un prototipo de tres diseños. Prototipo (desechable): `prototypes/pantalla-caja-prototype.html` en la rama `prototype/pantalla-caja`; se abre con doble clic y se cambia de diseño con la barra de abajo o `#a`, `#b`, `#c`. Es HTML, pero solo decide la disposición de la pantalla; se construye en Flutter (ticket 06).

1. **Dos Diseños de caja predefinidos** y el Dueño elige uno:
   - **Botones con foto** (A): categorías arriba y una cuadrícula de botones con foto o emoji, nombre y precio. Un toque en un Producto por pieza sin Presentaciones agrega 1; en los demás se abre una hoja para elegir la forma (por metro o pieza de 6 m) y escribir la Cantidad o el monto.
   - **Lista con buscador** (B): buscador y botón Escanear arriba, resultados en lista con código, Existencias y precio de cada forma. Al tocar un resultado se abre en la misma fila con la forma, la Cantidad (− y +) y Enter para agregar y volver al buscador.
2. **Escanear también en Botones con foto**: lleva un buscador con botón Escanear arriba de las categorías. El lector de código de barras funciona en los dos diseños sin tocar nada: un escaneo agrega 1 de la forma de ese código (el código de la pieza de 6 m agrega una pieza).
3. **Teclado primero (C) se descarta** como diseño. Lo que aporta queda en la hoja de Cantidad de los dos diseños: teclado numérico con decimales y el cambio Cantidad / Monto (Q) en unidades con decimales.
4. **Igual en los dos diseños**: la Venta en curso a la derecha en tablet y computadora, y en una barra abajo ("3 líneas · Q197.00 · Cobrar") en celular; tocar una línea permite cambiar su Cantidad o quitarla; Cliente CF por defecto; la misma pantalla de cobro.
5. **Ajustes dentro de cada diseño** (pocos, los del prototipo; Raul no pidió quitar ni agregar):
   - Botones con foto: tamaño de los botones (chico, mediano, grande), foto o solo color, y el orden de los botones, que el Dueño arrastra.
   - Lista con buscador: mostrar o no las Existencias en la lista.
6. **Dónde se elige**: en la configuración, por Caja, para que la tablet del mostrador use botones y la computadora use la lista. Solo el Dueño lo cambia. (Lectura de Claude, no se preguntó; se revisa en el ticket 12 de permisos si hace falta.)
