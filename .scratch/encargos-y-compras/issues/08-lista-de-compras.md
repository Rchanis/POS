# 08: Lista de compras por Proveedor

**What to build:** El Dueño ve en su celular lo que falta comprar, de Encargos y de Existencias bajas, y lo marca con un toque aunque no haya señal.

**Blocked by:** 02 (Encargo de punta a punta), 07 (Proveedores y último precio en cada uno), MVP 07 (Vender sin conexión), MVP 32 (Ajustes, Mínimo y Existencias bajas)

**Status:** done

- [x] Junta líneas de Encargos por comprar y Productos en o bajo su Mínimo, por Proveedor
  - Las Existencias todavía solo suben con Entradas: bajarán con la Venta (MVP 05). El Mínimo es un solo dato por Producto; lo demás es del MVP 32.
- [x] Con Encargos apagada, muestra solo lo de la tienda
- [x] Agregar a mano, cambiar la Cantidad de lo de la tienda y mover a otro Proveedor
- [x] Marcar comprado con un toque, con precio opcional, y desmarcar
- [x] Lo comprado para un Encargo aparece en él como "Viene en camino"
- [x] "No había" lo deja para el siguiente Viaje
  - Queda fuera de este Viaje sin marcarse como comprado. El Viaje se cierra en el ticket 10; el siguiente empieza sin esa marca.
- [x] Funciona sin conexión; marcar dos veces no duplica al sincronizar
- [x] Compras no se puede apagar con cosas compradas que no han llegado
  - Mientras no exista "Llegó" del Viaje (ticket 10), para apagarla hay que quitarles la marca de comprado.

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
