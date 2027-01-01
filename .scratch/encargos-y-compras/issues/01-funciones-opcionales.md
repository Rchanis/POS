# 01: Funciones opcionales por Negocio

**What to build:** El Dueño enciende o apaga Encargos, Compras y Códigos del proveedor para su Negocio; una tienda normal no ve ninguna.

**Blocked by:** MVP 04 (Registrar Caja y bajar el catálogo)

**Status:** ready-for-agent

- [x] Un Negocio nuevo empieza con las tres apagadas
- [ ] Solo el Dueño las cambia, y bajan a cada Caja con la configuración
  - Falta MVP 04 (registrar Caja). Lo demás está hecho y probado: solo el Dueño las cambia y bajan a todo dispositivo donde entre un Usuario del Negocio.
- [x] Códigos del proveedor pide Compras encendida
- [x] Lo apagado no aparece en menús, pantallas ni avisos, y no borra datos
  - Probado con menús, pantallas y los Códigos guardados. Todavía no hay avisos: cada ticket esconde los suyos con `caja.encendida`.
- [x] El servidor rechaza lo nuevo de una función apagada, pero acepta lo que sube tarde de la cola sin conexión
  - Probado en la API con una ruta y una operación inventadas; los Encargos de verdad llegan con el ticket 02, que también pone la cola del lado de la app.
- [x] Cada función puede dar un motivo que impide apagarla, y la pantalla lo muestra en una línea
  - Probado con motivos inventados; los de verdad los dan los tickets 02 (Encargos abiertos) y 08 (cosas compradas).

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
