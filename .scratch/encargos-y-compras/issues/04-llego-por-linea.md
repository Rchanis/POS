# 04: Llegó, cosa por cosa

**What to build:** El Usuario marca que una cosa de un Encargo ya está en la tienda; queda apartada para ese Cliente y se le puede avisar. Funciona con Compras apagada.

**Blocked by:** 02 (Encargo de punta a punta)

**Status:** ready-for-agent

- [x] Marcar "Llegó" en una línea la pasa a "En la tienda"
- [ ] Lo apartado no entra a las Existencias disponibles y no se puede vender a otro
  - Existencias: probado. Entregarlo lo vende solo a su Cliente y no toca Existencias (ticket 05). Falta la Venta normal (MVP 05) para probar que no se vende a otro.
- [x] Si llegó solo una parte, el Encargo lo dice y lo demás sigue abierto
- [x] Abre WhatsApp con el mensaje de lo que llegó y lo que falta pagar, sin decir que se envió
- [x] Lista de Encargos para entregar en el inicio
