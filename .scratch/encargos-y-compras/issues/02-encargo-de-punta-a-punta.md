# 02: Encargo de punta a punta

**What to build:** El Usuario anota un Encargo de un Cliente con una o varias cosas, del catálogo o descritas con palabras, y lo ve en una lista por estado. Puede cambiarle el precio mientras no se entregue.

**Blocked by:** 01 (Funciones opcionales por Negocio), MVP 20 (Permisos del Cajero y cambios de Usuarios), MVP 24 (Clientes y receptor de la Venta)

**Status:** ready-for-agent

- [ ] Encargo con Cliente, líneas, Cantidad, precio, costo estimado opcional y nota
- [ ] Una línea puede no ser un Producto y llevar foto o enlace
- [ ] El precio sugerido sale del costo y el porcentaje del Negocio, y se puede cambiar
- [ ] Cada línea tiene su estado y el del Encargo se deduce de ellas
- [ ] Cambiar el precio antes de entregar queda en el historial
- [ ] El Cajero anota Encargos pero no ve el costo estimado
- [ ] Desde el buscador de la caja sin resultados se abre un Encargo con lo escrito
- [ ] Se puede anotar sin conexión para un Cliente ya registrado, y reintentar no lo duplica
- [ ] No cambia Existencias ni Ventas netas
- [ ] Encargos no se puede apagar con Encargos abiertos

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
