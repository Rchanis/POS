# 02: Medidas y Precio e impuestos

**What to build:** Los dos módulos puros del spec, con interfaz chica y probados con los ejemplos del dominio (tubo por metro y pieza de 6 m, clavo por libra y caja de 50 lb, carne en cajas de kilos vendida por libra, refresco y fardo de 12, lasaña por porción). Todavía no hay pantalla: se demuestran con sus pruebas.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Unidades de medida predefinidas (pieza, metro, centímetro, pie, pulgada, kilo, libra, onza, gramo, quintal, litro, galón) con sus conversiones estándar
- [ ] Cada unidad dice si acepta decimales, hasta 3; una Cantidad con más decimales de los permitidos se rechaza
- [ ] Convierte entre Unidad base, Unidad de almacén y Presentación con su Equivalencia
- [ ] Da formato "3 cajas y 12 lb" para 162 lb con caja de 50 lb
- [ ] Venta por monto: Q20 de clavo a Q28/lb da 0.714 lb (redondeado a los decimales de la unidad)
- [ ] Total de línea con la Cantidad exacta, redondeado al centavo al final de la línea
- [ ] Precio sugerido de Presentación = precio base × Equivalencia
- [ ] Régimen General: gravable = total / 1.12 e IVA = total − gravable por línea; Pequeño Contribuyente sin desglose
- [ ] Aviso de CF desde el tope (Q2,500 como parámetro)
