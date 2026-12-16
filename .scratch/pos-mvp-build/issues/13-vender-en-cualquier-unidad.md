# 13: Vender en cualquier unidad

**What to build:** En la caja, un Producto con Presentaciones o con unidad con decimales abre una hoja para elegir la forma (por metro o pieza de 6 m) y escribir la Cantidad con teclado numérico. En unidades con decimales se cambia entre Cantidad y Monto (Q).

**Blocked by:** 05 (Primera Venta de contado en la Caja), 12 (Presentaciones, Unidad de almacén y Unidades propias)

**Status:** ready-for-agent

- [ ] Un Producto por pieza sin Presentaciones sigue agregando 1 con un toque
- [ ] Los demás abren la hoja con sus formas de venta y su precio
- [ ] El teclado acepta solo los decimales permitidos por la unidad
- [ ] "Q20 de clavo" calcula 0.714 lb y cobra Q20
- [ ] Vender una Presentación guarda la Cantidad en su unidad y su precio
- [ ] Prueba de widget de la hoja con el cambio Cantidad / Monto
