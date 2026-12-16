# 33: Entradas completas

**What to build:** El Cajero registra Entradas solo con Cantidades y el Dueño completa el Costo en "Entradas sin costo". El Dueño corrige la Equivalencia real, ve el margen nuevo y edita el precio ahí mismo, anula una Entrada entera y cambia el Costo a mano.

**Blocked by:** 18 (Existencias y Entradas con Costo promedio), 20 (Permisos del Cajero y cambios de Usuarios)

**Status:** ready-for-agent

- [ ] El Cajero registra Entradas sin ver ni escribir Costo
- [ ] "Entradas sin costo": al completar el Costo se promedia contra las Existencias y el Costo de ese momento
- [ ] Corregir la Equivalencia real en la línea (la caja trajo 41.3 kg) sube las Existencias por la Cantidad real
- [ ] El Dueño ve el margen nuevo por línea, con aviso si baja, y puede editar el precio ahí
- [ ] Anular una Entrada entera resta sus Existencias, queda en el historial y no recalcula el Costo hacia atrás
- [ ] Cambiar el Costo a mano queda en el historial
