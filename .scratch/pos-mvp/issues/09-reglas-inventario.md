# Inventario: entradas, ajustes, alertas y costo

Type: grilling
Status: resolved
Blocked by: 02

## Question

¿Cómo funcionan las Entradas (¿registran Costo, en qué unidad?), los Ajustes (motivos predefinidos, quién puede hacerlos, conteo físico parcial o total), las alertas de Existencias bajas (umbral por Producto, dónde aparecen) y el cálculo del Costo para el margen (costo promedio o último costo)? Usar el modelo de unidades decidido en el ticket 02.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 02 (Existencias y Costo en Unidad base; la Entrada usa cualquier unidad del Producto y corrige la Equivalencia real), ticket 03 (Costo preguntado por la unidad en que llega; Existencias iniciales como Entrada inicial) y ticket 04 (se vende en negativo; Entradas y Ajustes piden conexión). Términos nuevos o cambiados en `CONTEXT.md`: Costo, Producto, Mínimo, Conteo.

**Costo**

1. **Costo promedio**: cada Entrada mezcla lo que había con lo que llega (10 lb a Q8 + 50 lb a Q9 = Q8.83/lb). El Producto muestra también el último costo. Si las Existencias están en cero o negativo al llegar la Entrada, el Costo nuevo reemplaza al anterior.
2. **Costo guardado**: cada línea vendida y cada Ajuste guardan el Costo del momento, así el margen y las pérdidas de meses pasados no cambian cuando cambia el Costo.
3. **Cambiar el Costo a mano**: solo el Dueño, desde el Producto, sin registrar Entrada. Queda en el historial ("Costo cambiado de Q8.00 a Q8.50") y no mueve Existencias.
4. **Margen**: ganancia en quetzales y margen % sobre el precio de venta (precio Q12, Costo Q8.50 = Q3.50, 29 %). Solo lo ve el Dueño. Las líneas de Productos sin Costo quedan fuera del margen con un aviso ("margen calculado sin 12 Ventas de Productos sin costo"); su Costo no se toma como cero.

**Entradas**

5. **Forma**: una Entrada con varias líneas (escaneando o buscando), con texto libre opcional "de quién viene" y una nota. Sin catálogo de proveedores.
6. **Costo opcional**: si una línea no lleva Costo, el Costo del Producto no cambia y la línea queda en la lista "Entradas sin costo". Cuando el Dueño lo completa, se promedia en ese momento contra las Existencias y el Costo de ese momento; las Ventas ya hechas conservan su Costo.
7. **Quién**: el Cajero registra Entradas solo con Cantidades (no ve ni escribe Costo); el Dueño completa el Costo en "Entradas sin costo". El Dueño puede hacer todo.
8. **Precio**: una Entrada nunca cambia el precio de venta. Muestra el margen nuevo de cada línea, avisa si baja y deja al Dueño editar el precio ahí mismo.
9. **Corregir**: las Entradas no se editan. Solo el Dueño anula una Entrada entera: resta esas Existencias y queda en el historial. El Costo promedio no se recalcula hacia atrás; si quedó mal, el Dueño lo corrige a mano (punto 3) y registra la Entrada correcta.

**Ajustes**

10. **Motivos (lista fija)**: Conteo físico, Merma o vencido, Daño, Robo o faltante, Consumo propio, Devolución a proveedor y Otro (con nota obligatoria). Sin motivos propios del Negocio. Cada Ajuste guarda su valor al Costo del momento ("Q350 en merma este mes"); no toca el Costo promedio.
11. **Quién**: solo el Dueño aplica Ajustes. Cómo autoriza en el momento se decide en el ticket 12.

**Conteo**

12. **Conteo parcial**, sin congelar la venta: se eligen Productos (por categoría, escaneando, solo los de Existencias bajas o todos) y se escribe lo contado en Unidad de almacén + base ("3 cajas y 12 lb"). La diferencia se calcula contra las Existencias en el momento en que se contó cada Producto, para que lo vendido después no la cambie. Al aplicarlo se crea un Ajuste con motivo Conteo físico por cada Producto con diferencia.
13. **Conteo del Cajero**: el Cajero puede contar (por su cuenta o porque se lo pidieron) y el conteo queda "por revisar". El Dueño lo aplica todo o Producto por Producto.
14. **A ciegas**: el Cajero no ve las Existencias del sistema mientras cuenta. El Dueño sí, al contar y al revisar.
15. **Conteo largo**: se guarda el avance, se sigue después o desde otra Caja, y lo contado se puede mandar a revisar por partes. La captura pide conexión, como los Ajustes.
16. **Conteo solicitado o programado por el Dueño**: elige los Productos (igual que en el punto 12) y una fecha, una vez o repetido cada semana o cada mes con la misma selección. No se asigna a una persona: lo hace cualquier Cajero. Aparece como tarjeta en el inicio de la Caja ("Conteo pendiente: Tornillería, 35 Productos, para hoy"), sin notificaciones push. Pasada la fecha sigue pendiente y el Dueño lo ve "atrasado". Un conteo repetido no se acumula: el nuevo reemplaza al pendiente. El conteo rotativo (cada semana una parte distinta del catálogo) queda fuera del MVP.

**Existencias bajas**

17. **Mínimo** opcional por Producto, escrito en Unidad de almacén o base. Los Productos en o bajo su Mínimo, y todos los que están en negativo, aparecen en la lista "Existencias bajas" y como contador en el inicio del Dueño. Sin notificaciones push ni aviso en la caja en el MVP.

**Otros**

18. **"No llevar existencias"**: casilla por Producto para comida preparada o servicios (cortar tubo). No descuenta, no alerta y no entra en conteos; el Costo se escribe a mano si se quiere margen. Recetas que descuentan ingredientes quedan fuera del MVP.
19. **Historial por Producto**: Ventas, Entradas, Ajustes, anulaciones y cambios de Costo en orden, con quién lo hizo y las Existencias después de cada uno. El Cajero ve las Cantidades; solo el Dueño ve el Costo.
