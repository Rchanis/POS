# 06: Cancelar un Encargo

**What to build:** El Dueño cancela un Encargo y decide qué pasa con el Anticipo y con lo que ya llegó.

**Blocked by:** 03 (Anticipos y su lugar en el Corte de caja), 04 (Llegó, cosa por cosa), MVP 18 (Existencias y Entradas con Costo promedio), MVP 21 (Autorización del Dueño: cambiar precio y descuento), MVP 23 (Alta rápida y "Por completar"), MVP 27 (Abonos y Saldo a favor)

**Status:** done

- [x] "No se consiguió" devuelve todo el Anticipo
- [x] "El Cliente ya no lo quiere" permite devolver, dejar a favor o quedarse el Anticipo
- [x] La devolución en efectivo resta del esperado del Turno; lo que se queda la tienda no cuenta como Venta
- [x] Lo que ya llegó entra a Existencias; si no era Producto, queda "Por completar"
  - Lo comprado que no ha llegado entra con su Viaje. El editor de "Por completar" es de MVP 23.
- [x] El Saldo a favor sirve como Anticipo de otro Encargo, aunque el Cliente no tenga "Puede fiar"
  - Los Abonos y cobrar Fiado son de MVP 27; si el Cliente debe, lo que queda a favor baja lo que debe.
- [x] Pide conexión, y con Anticipo también Autorización del Dueño
  - Con Anticipo solo cancela un Dueño en su propia sesión; el servidor lo revisa. Autorizarlo dentro de la sesión del Cajero espera a MVP 19 y 21.

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
