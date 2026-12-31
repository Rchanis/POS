# 11: Código del proveedor y confirmar precio

**What to build:** El Dueño guarda el código de cada Proveedor, lo ve en la Lista de compras y abre desde ahí la página del Proveedor para confirmar el precio.

**Blocked by:** 03 (Proveedores y último precio en cada uno), 04 (Lista de compras por Proveedor), 05 (Revisión de precios), 10 (Funciones opcionales por Negocio)

**Status:** ready-for-agent

- [ ] Un código opcional por Producto y Proveedor, que conserva ceros al inicio
- [ ] Una línea de Encargo que no es Producto también puede llevar código
- [ ] Se ve y se copia en la Lista de compras, la Revisión de precios y el Encargo del Dueño
- [ ] Cambiar de Proveedor en la lista muestra el código de ese Proveedor
- [ ] El Proveedor tiene una dirección de búsqueda opcional con {codigo}, solo https
- [ ] "Buscar en" abre la página; la persona escribe el precio y queda la fecha en que se confirmó
- [ ] Confirmar un precio no cambia el Costo ni el último precio pagado
- [ ] Buscar por Código del proveedor encuentra el Producto
- [ ] El Cajero no ve el código

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
