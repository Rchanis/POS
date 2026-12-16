# 26: Límite de Fiado

**What to build:** El Dueño pone un Límite de Fiado por Cliente y elige para el Negocio si pasarlo avisa o bloquea. Al bloquear solo se frena la parte fiada que pasa del Límite. El Dueño puede autorizar con su PIN pasar el Límite o activar en el momento el Fiado de un Cliente nuevo.

**Blocked by:** 21 (Autorización del Dueño: cambiar precio y descuento), 25 (Venta al Fiado)

**Status:** ready-for-agent

- [ ] Límite opcional por Cliente; el Negocio elige avisar o bloquear
- [ ] Al bloquear, solo se frena la parte fiada que pasa del Límite y el resto se cobra con otro método
- [ ] Con Autorización del Dueño se pasa el Límite y la Venta queda "autorizada sobre el límite"
- [ ] Con Autorización del Dueño se activa "Puede fiar" a un Cliente en el momento
- [ ] Sin conexión el Límite solo avisa
- [ ] Si al sincronizar un Cliente queda sobre su Límite o con Saldo negativo, el Dueño recibe un aviso
