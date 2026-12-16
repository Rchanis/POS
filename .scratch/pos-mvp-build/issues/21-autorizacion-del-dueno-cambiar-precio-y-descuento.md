# 21: Autorización del Dueño: cambiar precio y descuento

**What to build:** El Cajero cambia el precio de una línea o da un descuento con la Autorización del Dueño: el PIN de un Dueño en la misma Caja, también sin conexión. Es el mecanismo que reusan Anulación, Devolución, Fiado y Alta rápida.

**Blocked by:** 19 (Cajeros con PIN y cambio de Usuario)

**Status:** ready-for-agent

- [ ] Cambiar precio o dar descuento pide el PIN de un Dueño, sin cambiar de Usuario
- [ ] Funciona sin conexión
- [ ] La línea guarda precio de lista, precio cobrado, descuento y quién autorizó
- [ ] Un PIN de Cajero no autoriza
- [ ] El mecanismo queda reutilizable para las demás acciones reservadas
