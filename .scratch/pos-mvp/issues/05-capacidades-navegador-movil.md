# Qué permite un navegador en el celular: sin conexión e impresoras térmicas

Type: research
Status: resolved
Blocked by: —

## Question

¿Qué puede hacer hoy una app web instalable (PWA) en Android, iPhone/iPad, Windows y Mac para: (1) funcionar sin conexión con almacenamiento local confiable y de buen tamaño; (2) imprimir en impresoras térmicas de tickets de 58/80 mm por Bluetooth y por USB (Web Bluetooth, WebUSB, Web Serial, apps puente, imprimir con el diálogo del sistema); (3) usar la cámara como lector de códigos de barras y aceptar lectores tipo teclado; (4) compartir un PDF o una imagen por WhatsApp? Señalar las limitaciones de iPhone en particular y qué impresoras económicas que se consiguen en Guatemala funcionan bien.

## Answer

Detalle completo, con tabla por plataforma, fuentes e incertidumbres: `.scratch/pos-mvp/research/05-capacidades-navegador-movil.md` en la rama `research/capacidades-navegador-movil`.

- **Sin conexión**: una PWA puede funcionar sin internet en todas las plataformas, con buena cuota de almacenamiento. En iPhone los datos locales pueden borrarse, y Safari y Firefox no sincronizan en segundo plano. Por eso los datos locales deben ser caché y cola de Ventas, no la fuente de verdad, y la sincronización ocurre con la app abierta.
- **Impresión térmica**:
  - Android con Chrome y computadoras: se puede imprimir 100 % desde la web (Web Bluetooth para impresoras BLE, Web Serial para Bluetooth clásico desde Chrome 138, WebUSB, o el driver con `window.print()`; en Android también la app RawBT).
  - **iPhone/iPad: ninguna API de hardware.** Solo AirPrint, impresoras de red Epson o Star, la app de la marca, o una app nativa (Capacitor).
- **Lector de códigos**: los lectores tipo teclado funcionan en todo. Por cámara, con el polyfill ZXing en WebAssembly.
- **WhatsApp**: compartir el PDF o la imagen con `navigator.share` funciona en Chrome Android, Safari y Chrome de escritorio. `wa.me` solo lleva texto.
- **Impresoras en Guatemala**: hay de 58 mm USB + Bluetooth a unos Q399. Falta probar en físico 2 o 3 modelos.
- **Incertidumbres principales**: Web Serial por USB en Android; el borrado de datos en PWA instaladas en iOS; qué impresoras locales son BLE.
