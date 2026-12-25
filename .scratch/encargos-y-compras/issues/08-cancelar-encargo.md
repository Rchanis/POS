# 08: Cancelar un Encargo

**What to build:** El Dueño cancela un Encargo y decide qué pasa con el Anticipo y con lo ya comprado.

**Blocked by:** 02 (Anticipos y su lugar en el Corte de caja), 06 (Llegó: apartar y dar entrada), MVP 21 (Autorización del Dueño: cambiar precio y descuento), MVP 27 (Abonos y Saldo a favor)

**Status:** ready-for-agent

- [ ] "No se consiguió" devuelve todo el Anticipo
- [ ] "El Cliente ya no lo quiere" permite devolver, dejar a favor o quedarse el Anticipo
- [ ] La devolución en efectivo resta del esperado del Turno
- [ ] Lo ya comprado entra a Existencias; si no era Producto, queda "Por completar"
- [ ] El Saldo a favor sirve como Anticipo de otro Encargo
- [ ] Con Anticipo pide Autorización del Dueño

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
