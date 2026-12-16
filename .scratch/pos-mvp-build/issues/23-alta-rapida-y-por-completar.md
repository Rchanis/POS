# 23: Alta rápida y "Por completar"

**What to build:** Al escanear un código desconocido, el Dueño crea el Producto con solo nombre, precio y Unidad base, también sin conexión, y sigue vendiendo. Una lista "Por completar" junta los de Alta rápida y los que no tienen Costo o Existencias. Con el ajuste "Alta rápida al vender" encendido, el Cajero puede hacerla con Autorización del Dueño.

**Blocked by:** 17 (Lector de código de barras), 18 (Existencias y Entradas con Costo promedio), 21 (Autorización del Dueño: cambiar precio y descuento)

**Status:** ready-for-agent

- [ ] Desde "código no registrado", el Dueño crea el Producto y queda agregado a la Venta
- [ ] Funciona sin conexión y sube por la cola
- [ ] "Por completar" lista los de Alta rápida y los que no tienen Costo o Existencias
- [ ] El ajuste viene apagado; encendido, el Cajero la hace con Autorización del Dueño
