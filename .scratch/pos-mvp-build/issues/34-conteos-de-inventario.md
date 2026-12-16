# 34: Conteos de inventario

**What to build:** El Dueño o el Cajero hacen un Conteo parcial sin detener la venta, eligiendo Productos por categoría, escaneo, Existencias bajas o todos. El Cajero cuenta a ciegas y manda a revisar por partes; el Dueño aplica todo o Producto por Producto.

**Blocked by:** 20 (Permisos del Cajero y cambios de Usuarios), 32 (Ajustes, Mínimo y Existencias bajas)

**Status:** ready-for-agent

- [ ] Elegir Productos por categoría, escaneo, Existencias bajas o todos
- [ ] Contar en Unidad de almacén + base, a ciegas para el Cajero
- [ ] La diferencia se calcula contra las Existencias del momento en que se contó cada Producto
- [ ] Guardar avance y seguir después o desde otra Caja
- [ ] El Dueño aplica todo o por Producto, creando un Ajuste "Conteo físico" por cada diferencia
- [ ] Productos sin Existencias no entran
- [ ] Pide conexión
