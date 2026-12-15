# Modelo de unidades de medida y conversión compra/venta

Type: grilling
Status: resolved
Blocked by: —

## Question

¿Cómo se modelan las Unidades de medida y la conversión entre la unidad en que se compra y la unidad en que se vende, de forma que sirva igual para tubo (pieza de 6 m vendida por metro), carne (caja en kilos vendida por libra), clavo (caja vendida por libra o por unidad) y lasaña (bandeja vendida por porción)? Definir: si un Producto tiene una o varias unidades de venta, en qué unidad se llevan las Existencias, cómo se redondea, qué unidades vienen predefinidas y cuáles crea el Negocio, y cómo se calculan precio y Costo por unidad.

## Answer

Resuelto con Raul (2026-12-15). Términos nuevos en `CONTEXT.md`: Unidad base, Unidad de almacén, Presentación, Equivalencia.

1. **Unidad base**: cada Producto tiene una, elegida al crearlo y fija una vez que tiene movimientos. En ella se llevan las Existencias y el Costo, y es su unidad de venta principal.
2. **Unidad de almacén** (opcional): solo para ver y contar Existencias en otra unidad, con su Equivalencia. Ejemplo: clavo con base libra y almacén caja de 50 lb; 162 lb se muestran como "3 cajas y 12 lb" y el conteo físico se puede escribir así. No se separan cajas abiertas de cerradas.
3. **Presentaciones**: cero o más por Producto, cada una con su Unidad de medida, su Equivalencia a la Unidad base, su precio propio y su propio código de barras. Al venderla se descuenta su Equivalencia de las Existencias. Ejemplos: tubo por metro con Presentación pieza de 6 m; refresco por unidad con Presentación fardo de 12.
4. **Precio de una Presentación**: se sugiere como precio base × Equivalencia y el Dueño lo puede cambiar (precio por mayor sin reglas de descuento).
5. **Unidades predefinidas**: pieza, metro, centímetro, pie, pulgada, kilo, libra, onza, gramo, litro y galón, con sus conversiones estándar. El Negocio crea unidades propias sin conversión estándar (porción, bandeja, caja, rollo, docena); su Equivalencia se define en cada Producto. Al agregar una unidad estándar como Presentación (kilo a un Producto en libras), la Equivalencia se llena sola.
6. **Decimales**: cada Unidad de medida dice si acepta decimales (pieza y porción no; metro, libra, kilo sí), hasta 3 decimales. El precio de cada línea se calcula con la Cantidad exacta y se redondea al centavo al final de la línea.
7. **Venta por monto**: en unidades con decimales el Cajero puede escribir el monto y el sistema calcula la Cantidad (Q20 ÷ Q28/lb = 0.714 lb).
8. **Entradas**: se registran en cualquiera de las unidades que el Producto ya tiene (base, almacén, Presentación o una unidad estándar convertible); no hay unidad de compra aparte. La Equivalencia guardada es una sugerencia que se corrige con lo que llegó en realidad (la caja de carne trajo 41.3 kg). Las Existencias suben por la Cantidad real.
9. **Costo**: por Unidad base, calculado desde la Entrada (costo total ÷ Cantidad real en Unidad base: caja de Q400 con 50 lb = Q8.00/lb). El Costo de una Presentación es Costo base × Equivalencia. Cómo se combina el Costo entre varias Entradas (promedio o último) se decide en el ticket 09.
