# 02: Encargo de punta a punta

**What to build:** El Usuario anota un Encargo de un Cliente con una o varias cosas, del catálogo o descritas con palabras, y lo ve en una lista por estado. Puede cambiarle el precio mientras no se entregue.

**Blocked by:** 01 (Funciones opcionales por Negocio), MVP 20 (Permisos del Cajero y cambios de Usuarios), MVP 24 (Clientes y receptor de la Venta)

**Status:** ready-for-agent

- [x] Encargo con Cliente, líneas, Cantidad, precio, costo estimado opcional y nota
- [x] Una línea puede no ser un Producto y llevar foto o enlace
- [x] El precio sugerido sale del costo y el porcentaje del Negocio, y se puede cambiar
- [x] Cada línea tiene su estado y el del Encargo se deduce de ellas
- [x] Cambiar el precio antes de entregar queda en el historial
  - Por ahora solo lo cambia el Dueño: el Cajero lo haría con Autorización del Dueño (MVP 21, sin construir).
- [x] El Cajero anota Encargos pero no ve el costo estimado
- [x] Desde el buscador de la caja sin resultados se abre un Encargo con lo escrito
  - El buscador está en "Productos", que todavía no vende; el MVP lo amplía a Vender.
- [x] Se puede anotar sin conexión para un Cliente ya registrado, y reintentar no lo duplica
- [ ] No cambia Existencias ni Ventas netas
  - Faltan Existencias (MVP 18) y Ventas (MVP 05 y 41) para probarlo. Hoy se cumple porque anotar o cambiar un Encargo solo escribe en sus propias tablas.
- [x] Encargos no se puede apagar con Encargos abiertos

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
