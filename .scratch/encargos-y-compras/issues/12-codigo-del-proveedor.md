# 12: Código del proveedor

**What to build:** El Dueño guarda el código con que cada Proveedor conoce un Producto y lo ve en la Lista de compras.

**Blocked by:** 07 (Proveedores y último precio en cada uno), 08 (Lista de compras por Proveedor)

**Status:** done

- [x] Un código opcional por Producto y Proveedor, que conserva ceros al inicio
  - Dos Productos pueden tener el mismo en un Proveedor; la app avisa. Ponerlo o cambiarlo pide conexión.
- [x] Una línea de Encargo que no es Producto también puede llevar código
  - Uno por Proveedor.
- [x] Se ve y se copia en la Lista de compras, la Revisión de precios y el Encargo
- [x] Cambiar de Proveedor en la lista muestra el código de ese Proveedor
  - Si no tiene, propone el de otro Proveedor cuyo nombre empieza con la misma palabra de más de 3 letras. Se guarda solo si la persona lo confirma.
- [x] Buscar por Código del proveedor encuentra el Producto
  - El código exacto o, con 3 letras o más, su comienzo. También sin conexión.
- [x] El Cajero no ve el código
- [x] Con la función apagada no aparece en ninguna parte
  - No se borra. Un Encargo anotado sin conexión con código sube igual.
