# 14: Asistente del primer Producto

**What to build:** El Dueño da de alta su primer Producto con un asistente de 7 pasos que usa el nombre del Producto en cada pregunta, sugiere la Unidad base por el nombre (tubo → metro, carne → libra), ofrece solo las Presentaciones que aplican y pregunta el Costo en la unidad del proveedor.

**Blocked by:** 12 (Presentaciones, Unidad de almacén y Unidades propias)

**Status:** ready-for-agent

- [ ] Los 7 pasos usan el nombre del Producto en cada pregunta
- [ ] Sugiere la Unidad base por el nombre y se acepta con un toque
- [ ] Solo ofrece Presentaciones que aplican a esa Unidad base, y pide la Equivalencia solo si no hay conversión estándar
- [ ] "¿Cuánto le cuesta la pieza?" calcula el Costo por Unidad base
- [ ] Solo nombre, Unidad base y precio son obligatorios
- [ ] Cuánto tiene ahora (Unidad de almacén + base) queda como Entrada inicial si ya existe el inventario (ticket 18); si no, el paso se oculta
