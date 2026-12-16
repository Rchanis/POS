# 20: Permisos del Cajero y cambios de Usuarios

**What to build:** La API y la app separan lo del Cajero de lo del Dueño. El Cajero no ve Costo, margen ni reportes y solo ve las Ventas del Turno abierto de su Caja. El Dueño desactiva a un Cajero o le reinicia el PIN, y una Caja sin conexión se entera al sincronizar.

**Blocked by:** 06 (Subir las Ventas al servidor), 19 (Cajeros con PIN y cambio de Usuario)

**Status:** ready-for-agent

- [ ] La API rechaza al Cajero toda acción "solo con sesión de Dueño" del spec
- [ ] El Cajero no ve Costo ni margen en ninguna pantalla ni respuesta
- [ ] El Cajero ve solo las Ventas del Turno abierto de su Caja; otras solo por número, escaneo o Cliente
- [ ] Desactivar a un Cajero no lo borra y lo que hizo queda a su nombre
- [ ] Reiniciar el PIN de un Cajero
- [ ] Una Caja sin conexión aplica la desactivación o el PIN nuevo al sincronizar; lo hecho mientras tanto queda a su nombre
