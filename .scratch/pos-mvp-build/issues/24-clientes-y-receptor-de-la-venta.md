# 24: Clientes y receptor de la Venta

**What to build:** El Cajero registra Clientes con nombre y teléfono (NIT/CUI y nota opcionales), con conexión. La Venta es a Consumidor Final por defecto y se le puede escribir NIT o CUI y nombre. Desde Q2,500 la caja avisa que hace falta NIT o CUI, sin bloquear.

**Blocked by:** 06 (Subir las Ventas al servidor)

**Status:** ready-for-agent

- [ ] Registrar Cliente pide conexión; nombre y teléfono son obligatorios
- [ ] Un teléfono repetido pregunta "Ya existe un Cliente con este teléfono. ¿Es el mismo?"
- [ ] Los Clientes bajan a la Caja
- [ ] La Venta es CF por defecto; se puede poner NIT o CUI y nombre, y sale en el Ticket
- [ ] Desde el tope de CF (Q2,500) aparece el aviso sin bloquear
