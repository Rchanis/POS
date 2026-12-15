# Investigación 05: Qué permite un navegador (PWA) en el celular, tablet y computadora

Ticket: `.scratch/pos-mvp/issues/05-capacidades-navegador-movil.md`
Fecha de la investigación: 2026-12-15
Alimenta a: `06-plataforma-pwa-o-nativa.md`

## Respuesta corta

- **Sin conexión y almacenamiento**: funciona en las cuatro plataformas. Service Worker + IndexedDB/Cache están en todos los navegadores modernos, y las cuotas son grandes (del orden del 60 % del disco por origen en Chrome y en Safari 17+). El punto débil es iPhone/iPad: Safari borra los datos creados por script de un sitio que no se usó en 7 días de uso del navegador; las web apps agregadas a la pantalla de inicio llevan su propio contador, y `navigator.storage.persist()` existe en Safari desde 15.2, pero hay reportes de borrados igual. Conclusión: los datos locales sirven como caché y cola de ventas pendientes, nunca como única copia; hay que sincronizar con el servidor en cuanto haya internet. **Background Sync no existe en Safari ni en Firefox**: la sincronización debe hacerse mientras la app está abierta.
- **Impresoras térmicas**: en **Android con Chrome** hay buenas opciones dentro del navegador: Web Bluetooth (solo BLE), WebUSB y Web Serial (por Bluetooth clásico/RFCOMM desde Chrome 138). En **Windows/Mac con Chrome o Edge** también: WebUSB, Web Serial y Web Bluetooth. En **iPhone/iPad no hay ninguna API de hardware** (ni Bluetooth, ni USB, ni Serial). Apple se opone formalmente a las tres y Safari 27 sigue sin ellas. En iPhone, una PWA solo puede imprimir de alguna de estas formas: (a) el diálogo de impresión del sistema hacia una impresora **AirPrint**, que es rara y cara entre las térmicas; (b) una impresora **de red (Wi-Fi/Ethernet)** que acepte impresión por HTTP desde el navegador (Epson ePOS / Star WebPRNT), que es más cara; (c) pasar el trabajo a una **app puente** de la marca (Star PassPRNT, Epson) por esquema de URL; o (d) un navegador alternativo con Web Bluetooth (Bluefy, WebBLE), lo que significa pedirle al cliente que use otro navegador.
- **Lector de códigos**: los lectores USB/Bluetooth "tipo teclado" (HID) funcionan en **todas** las plataformas, también en iPhone, sin ninguna API especial. La cámara como lector, con la API nativa `BarcodeDetector`, solo funciona en Chrome Android y en Chrome de macOS/ChromeOS. En Windows y en iPhone hay que usar una librería WebAssembly (polyfill `barcode-detector` basado en ZXing), que funciona bien en todas.
- **Compartir PDF/imagen por WhatsApp**: Web Share con archivos (`navigator.share({files})`) funciona en Chrome Android, Safari iOS/macOS (desde 14), Chrome Windows (desde 89) y Chrome macOS (desde 128). **No funciona en Firefox de escritorio ni dentro de WebViews de Android.** El PDF aparece en la hoja de compartir del sistema y el usuario elige WhatsApp. No se puede abrir WhatsApp directo con el archivo (`wa.me` solo lleva texto). En iOS, si se manda texto junto con el archivo, el texto puede perderse: conviene compartir solo el archivo.

**Implicación para el ticket 06**: una PWA cubre bien Android y computadoras, también para imprimir por Bluetooth/USB. El hueco grande es **imprimir desde iPhone/iPad a una térmica barata Bluetooth**: una PWA pura no puede hacerlo. Si el iPhone es una plataforma de caja importante, se necesita un envoltorio nativo (Capacitor + plugin de impresora), una impresora de red compatible (Epson/Star) o aceptar que en iPhone solo se comparta el ticket por WhatsApp/PDF y no se imprima.

## Tabla de capacidades por plataforma

Leyenda: ✅ sí · ⚠️ con condiciones · ❌ no. "Android" = Chrome para Android (Samsung Internet suele seguirlo). "iPhone/iPad" = Safari y cualquier navegador de iOS fuera de la UE, porque todos usan WebKit. "Windows/Mac" = Chrome/Edge salvo que se indique.

| Capacidad | Android (Chrome) | iPhone/iPad (Safari/WebKit) | Windows (Chrome/Edge) | Mac (Chrome/Edge) | Mac (Safari) |
|---|---|---|---|---|---|
| Instalable (PWA / pantalla de inicio) | ✅ | ✅ (desde iOS 26 cualquier sitio agregado abre como web app por defecto) | ✅ | ✅ | ✅ (Dock, Safari 17+) |
| Service Worker (funciona sin conexión) | ✅ | ✅ (11.3+) | ✅ | ✅ | ✅ |
| IndexedDB | ✅ | ✅ | ✅ | ✅ | ✅ |
| Cuota por origen | ~60 % del disco | ~60 % del disco (Safari 17+); antes 1 GiB inicial | ~60 % | ~60 % | ~60 % |
| `navigator.storage.persist()` | ✅ (55+) | ✅ (15.2+), lo concede automáticamente según el uso | ✅ | ✅ | ✅ (15.2+) |
| Borrado a los 7 días sin uso | ❌ (no aplica) | ⚠️ sí, para datos creados por script en Safari; la web app instalada lleva su propio contador | ❌ | ❌ | ⚠️ sí |
| Background Sync / Periodic Sync | ✅ | ❌ | ✅ | ✅ | ❌ |
| Web Bluetooth (solo BLE, no Bluetooth clásico) | ✅ | ❌ (solo con navegadores de terceros como Bluefy/WebBLE o la extensión iOSWebBLE) | ✅ (Win10 1703+) | ✅ | ❌ |
| WebUSB | ✅ (con cable OTG) | ❌ | ⚠️ existe, pero el driver de Windows "toma" la impresora (ver notas) | ✅ | ❌ |
| Web Serial | ⚠️ desde Chrome 138 por Bluetooth RFCOMM (SPP); en 148 se amplía, pero el puerto serie USB depende de Android | ❌ | ✅ (89+) | ✅ | ❌ |
| Imprimir con el diálogo del sistema (`window.print()`) | ⚠️ necesita un "servicio de impresión" instalado (p. ej. RawBT o el plugin de la marca) | ⚠️ solo impresoras AirPrint | ✅ con el driver de la impresora | ✅ con el driver CUPS | ✅ con el driver CUPS |
| HTTP a impresora de red (Epson ePOS / Star WebPRNT) | ✅ (Chrome 142+ pide permiso de "red local") | ⚠️ posible, pero exige HTTPS y certificado en la impresora; no verificado en iOS reciente | ✅ (permiso de red local) | ✅ | ⚠️ igual que iOS |
| `BarcodeDetector` nativo (cámara) | ✅ (83+) | ❌ (detrás de un flag desde Safari 17) | ❌ | ✅ (macOS) | ❌ |
| Lector de códigos por cámara con WASM (ZXing) | ✅ | ✅ | ✅ | ✅ | ✅ |
| Lector tipo teclado (HID USB/Bluetooth) | ✅ | ✅ | ✅ | ✅ | ✅ |
| Web Share de texto/URL | ✅ | ✅ | ✅ | ✅ (128+) | ✅ |
| Web Share con archivos (PDF/imagen) | ✅ (76+) | ✅ (14+) | ✅ (89+) | ✅ (128+) | ✅ (14+) |

Firefox: no tiene Web Bluetooth, WebUSB ni Background Sync. Web Share solo funciona en Android, sin archivos según BCD. Tiene Web Serial en escritorio desde la versión 151. Para la caja conviene recomendar Chrome/Edge.

## 1. Funcionar sin conexión y almacenamiento local

**Qué hay**
- Service Workers e IndexedDB están en todos los navegadores actuales (caniuse: Safari 11.1/iOS 11.3+, Chrome 45+, IndexedDB 2.0 en todos). [caniuse serviceworkers][ciu-sw], [caniuse indexeddb2][ciu-idb]
- **Cuotas** (MDN, "Storage quotas and eviction criteria"):
  - Chrome/Edge: hasta el 60 % del disco por origen, tanto en modo persistente como en el de "mejor esfuerzo". El navegador usa como máximo el 80 % del disco en total.
  - Safari/WebKit (17+): ~60 % del disco por origen en apps navegador. Una web app guardada en la pantalla de inicio o en el Dock tiene la misma cuota. El tope global es el 80 % en navegadores y el 20 % en apps con WebView. Antes de Safari 17 había 1 GiB inicial y luego se pedía permiso.
  - Firefox: el menor entre el 10 % del disco y 10 GiB en mejor esfuerzo; hasta el 50 % si es persistente.
  - Para un POS (catálogo de miles de productos + ventas de días/semanas) el espacio no es problema en ninguna plataforma. [MDN quotas][mdn-quota]
- **`navigator.storage.persist()`**: Chrome 55+, Firefox 57+, Safari 15.2+ (BCD). Safari y Chrome lo conceden o niegan solos, según cuánto se ha usado el sitio, sin preguntarle al usuario. Firefox muestra un aviso. Los orígenes persistentes quedan fuera del desalojo automático. [BCD StorageManager][bcd-sm], [MDN quotas][mdn-quota]
- **Desalojo de 7 días (Safari)**: si un origen no tiene interacción del usuario en 7 días de uso de Safari, Safari borra los datos creados por script (IndexedDB, localStorage, Cache, Service Worker). Las cookies puestas por el servidor quedan exentas. Según la aclaración de WebKit (2020), esto aplica a Safari, y las web apps de pantalla de inicio "tienen su propio contador de días de uso". En la práctica, si la app se usa a diario no la afecta. Pero hay reportes de desarrolladores (WebKit bug 237350) de pérdidas de sesión en apps instaladas aun usándolas. El post "Updates to Storage Policy" (Safari 17) dice que un origen en modo persistente o con una página activa puede quedar excluido del desalojo. [MDN quotas][mdn-quota], [WebKit storage policy][wk-storage], [WebKit bug 237350][wk-237350]
- **Background Sync / Periodic Background Sync**: solo en Chromium. WebKit tiene posición oficial "oppose", y Firefox tampoco lo implementa. En iPhone no se puede reintentar el envío de ventas con la app cerrada. [caniuse background-sync][ciu-bs], [BCD SyncManager][bcd-sync], [WebKit standards positions][wk-pos]
- **iOS 26**: todo sitio agregado a la pantalla de inicio se abre como web app por defecto, aunque no tenga manifiesto. El usuario puede desactivar "Abrir como web app". [WebKit WWDC25][wk-wwdc25], [heise][heise-ios26]
- **UE**: en iOS 17.4 Apple anunció que quitaría las web apps de pantalla de inicio en la UE y lo revirtió en marzo de 2024. No encontré cambios posteriores, y no afecta a Guatemala. [MacRumors][mr-eu]

**Recomendación técnica**: IndexedDB como base local, pedir `persist()` al instalar, sincronizar en primer plano (al abrir la app, al recuperar la conexión y tras cada venta), y avisar en la pantalla si hay ventas sin subir. En iPhone, instruir al usuario a instalar la app en la pantalla de inicio.

## 2. Imprimir en impresoras térmicas de 58/80 mm

### 2.1 Datos de soporte (caniuse, actualizado al 2026-12-12; BCD 8.1.x)
- **Web Bluetooth**: Chrome/Edge en Android, ChromeOS, Mac y Windows (Linux con flag). Samsung Internet sí. Safari (macOS 27.x, iOS 27.x) y Firefox no. WebKit tiene posición "oppose". **Solo habla BLE (GATT)**, no Bluetooth clásico (SPP). `getDevices()` (reconectar sin volver a elegir la impresora) sigue detrás de un flag, así que la primera conexión de cada sesión necesita un toque del usuario en el selector. [caniuse web-bluetooth][ciu-bt], [estado de implementación][wb-status], [WebKit positions][wk-pos]
- **WebUSB**: Chrome/Edge escritorio y Android. Safari y Firefox no; WebKit "oppose". En Windows, si la impresora tiene su driver instalado, el driver la "reclama" y WebUSB no puede usarla. La alternativa es que el driver cree un puerto COM virtual y usar Web Serial (no funciona con los drivers de Star). En Android hace falta un cable/adaptador OTG. [caniuse webusb][ciu-usb], [README WebUSBReceiptPrinter][niels-usb]
- **Web Serial**: Chrome/Edge escritorio desde la 89; Firefox escritorio desde la 151. En Android, Chrome 138 lo habilitó **solo para puertos Bluetooth RFCOMM (SPP)**, que es justo el protocolo de las impresoras Bluetooth "clásicas" baratas. Chrome 148 (estable el 5 de mayo de 2026) lista "Web Serial API on Android" completo, pero el hilo de blink-dev indica que los puertos serie USB solo aparecen si Android los expone (Android 17). Safari no; WebKit "oppose". [caniuse web-serial][ciu-serial], [BCD Serial][bcd-serial], [Chrome 148][chrome-148], [blink-dev Intent to Ship][blink-serial]
- **Local Network Access** (Chrome 142+): para hablarle por HTTP a una impresora de red desde una página HTTPS, Chrome ahora pide un permiso de "red local", y ya no hace falta instalar certificados autofirmados. Odoo lo usa con las Epson TM-m30. [Odoo LNA][odoo-lna]

### 2.2 Cómo imprimen hoy los POS web (opciones para el ticket 06)

| Vía | Plataformas | Impresoras | Notas |
|---|---|---|---|
| **ESC/POS por Web Bluetooth** (librería `@point-of-sale/webbluetooth-receipt-printer` + `receipt-printer-encoder`) | Android, Windows, Mac (Chrome/Edge) | Impresoras BLE que exponen el servicio `0x18F0` (POS-5805, Xprinter, MPT-II, genéricas), Epson TM-P20II, Star SM-L200 y "cat printers" | Gratis y 100 % web. Hay que elegir la impresora en cada sesión. Muchas baratas son **solo Bluetooth clásico** y no aparecen: comprobar "BLE"/"Bluetooth 4.0 dual" antes de comprar. [niels-bt][niels-bt] |
| **ESC/POS por Web Serial sobre Bluetooth RFCOMM** | Android Chrome 138+; escritorio con puerto COM | Impresoras Bluetooth clásicas (SPP), que es la mayoría de las baratas | Cubre justo las impresoras que Web Bluetooth no ve. Hay que emparejar la impresora antes en los ajustes de Android. Librería `@point-of-sale/webserial-receipt-printer`. [ciu-serial][ciu-serial], [niels-serial][niels-serial] |
| **ESC/POS por WebUSB** | Android (OTG), Mac, Linux, ChromeOS; Windows solo sin driver | Impresoras USB ESC/POS (Xprinter XP-58/80, 3nStar, Epson TM-T20) | En Windows conviene más el driver + `window.print()` o Web Serial. [niels-usb][niels-usb] |
| **App puente en Android: RawBT** (u otras como "Bluetooth Print") | Android | Casi cualquier ESC/POS Bluetooth/USB/red | La web manda los datos con un enlace/intent `rawbt:` o con "Compartir/Imprimir". RawBT también funciona como **servicio de impresión** de Android, así que `window.print()` también sirve. Es lo más usado en POS web económicos de Latinoamérica. El formato exacto del enlace no está verificado en la fuente oficial (rawbt.ru bloqueado). [RawBT APKMirror][rawbt-apk], [ionic4-print-rawbt][rawbt-ionic], [open-escpos-print-service][open-escpos] |
| **Diálogo del sistema** (`window.print()` con CSS `@page { size: 58mm auto }`) | Windows/Mac con driver; Android con servicio de impresión; iOS solo AirPrint | Cualquiera con driver; en iOS solo AirPrint | Lo más simple en computadora. Muestra un diálogo en cada impresión salvo que Chrome se abra con `--kiosk-printing`. En iPhone casi ninguna térmica barata es AirPrint. Star tuvo modelos AirPrint (TSP654II AirPrint, TSP650II, TSP800II), pero son caros. [Star EMEA iOS][star-ios], [AppleInsider][star-airprint] |
| **Impresora de red con SDK web** (Epson ePOS SDK JS / Star WebPRNT, CloudPRNT) | Todas, incluido iPhone | Epson TM-m30II/III, TM-T20III con red; Star con LAN/WLAN | Funciona desde Safari porque es HTTP. Exige que la impresora acepte HTTPS (certificado) o, en Chrome 142+, el permiso de red local. Es la vía que Odoo POS recomienda; Odoo dice explícitamente "las impresoras Bluetooth no son compatibles". La release note del SDK Epson v2.27 lista iOS Safari solo hasta 16.0 en pruebas. [Odoo receipt printers][odoo-printers], [Odoo SSC][odoo-ssc], [Epson ePOS SDK JS][epson-sdk] |
| **Apps puente en iOS de la marca** (Star PassPRNT, Epson TM Print Assistant) | iPhone/iPad | Solo Star o solo Epson | Safari abre la app con un esquema de URL que lleva el ticket, la app imprime y vuelve. Solo sirve con impresoras de esa marca. PassPRNT existe en la App Store; no verifiqué el estado de la app de Epson. [Star PassPRNT][passprnt] |
| **Navegador iOS con Web Bluetooth** (Bluefy, WebBLE, extensión iOSWebBLE) | iPhone/iPad | BLE | Hay que pedirle al cliente que use otro navegador. Las reseñas son mixtas. Fallback, no plan principal. [Bluefy][bluefy], [nota caniuse][ciu-bt] |
| **Envoltorio nativo (Capacitor)** | Android e iOS (+ web) | Bluetooth clásico/BLE, USB, red | Plugins activos en npm a dic-2026: `@capacitor-community/bluetooth-le` (~207 k descargas/sem), `@delicity/capacitor-thermal-printer`, `@bricks-soft/capacitor-thermal-printer` (BT/TCP/USB), `@devlas/capacitor-thermal-printer`. Ojo: **iOS no permite Bluetooth clásico SPP a impresoras sin certificación MFi**, así que en iPhone una app nativa también necesita una impresora BLE o MFi (inferencia, no verificada en este ticket). [npm search][npm-cap] |
| **Agente local en Windows** (QZ Tray) | Windows/Mac/Linux | Cualquiera con driver | Impresión silenciosa sin diálogo. Requiere instalar un programa y tiene licencia comercial. [qz-tray npm][qz] |

### 2.3 Limitaciones de iPhone/iPad (resumen)
1. Sin Web Bluetooth, WebUSB ni Web Serial en ningún navegador del App Store fuera de la UE: todos usan WebKit, y WebKit tiene posición "oppose" en las tres.
2. `window.print()` solo llega a impresoras AirPrint; las térmicas de 58 mm baratas no lo son.
3. Sin Background Sync: los envíos pendientes solo salen con la app abierta.
4. Riesgo de desalojo de datos (regla de 7 días): mitigarlo instalando en la pantalla de inicio + `persist()` + sincronización frecuente.
5. Web Share con archivos sí funciona, pero el texto que acompaña al archivo puede perderse (WebKit bug 251500).
6. `BarcodeDetector` no está activado: hay que usar WASM (funciona).

### 2.4 Impresoras económicas en Guatemala (verificación débil)
- Única oferta guatemalteca encontrada con precio: **impresora térmica 58 mm "Sigma Mobile" USB + Bluetooth, Q399** en Pacifiko. [Pacifiko][pacifiko]
- Modelos genéricos ESC/POS que circulan en la región (Mercado Libre MX/CO/CL) y que las librerías web conocen: **Xprinter** (XP-58IIH solo USB; XP-P203A y otras portátiles), **GOOJPRT PT-210/PT-260** (Bluetooth 4.0), **3nStar RPT001**, "POS-5805/POS-8360" genéricas. [ML][ml-pt210], [3nStar ficha][3nstar]
- Gama media con buen soporte web: **Epson TM-T20III / TM-m30III** (ePOS por red, recomendada por Odoo) y **Star** (TSP143IV, mC-Print3, SM-L200 BLE). Más caras.
- **Regla práctica de compra**:
  - Para Android + PWA, una impresora Bluetooth **dual (clásico + BLE)** o USB ESC/POS de 58/80 mm. Con Web Serial RFCOMM, también sirven las solo clásicas.
  - Para iPhone sin app nativa, solo sirve una impresora de red Epson/Star (ePOS/WebPRNT) o una AirPrint.
  - Para Windows, cualquier USB con driver + `window.print()`.
- Hay que probar en físico 2 o 3 modelos baratos comprados en Guatemala (Pacifiko, Intelaf, Click, distribuidores 3nStar) para confirmar BLE, el juego de caracteres (tildes y ñ con code page 858/1252) y el ancho de 32/48 columnas.

## 3. Cámara como lector de códigos y lectores tipo teclado

- **`BarcodeDetector`**: Chrome Android 83+ (también WebView y Samsung). Chrome escritorio solo en macOS y ChromeOS, **no en Windows/Linux**. Safari 17+ solo con el flag "Shape Detection API" desactivado por defecto. Firefox no. WebKit tiene posición "support" para Shape Detection, pero no lo ha activado. [BCD BarcodeDetector][bcd-barcode], [WebKit positions][wk-pos]
- **Alternativa universal**: el polyfill `barcode-detector` (npm 3.2.6, ZXing en WebAssembly) implementa la misma API en todos los navegadores, iPhone incluido. `html5-qrcode` es otra opción, pero la última versión publicada es la 2.3.9. La cámara (`getUserMedia`) funciona en las PWA de iOS. [npm barcode-detector][npm-bd]
- **Lectores tipo teclado (HID)**: escriben como un teclado y terminan con Enter, así que no necesitan ninguna API. Funcionan en Android, iPhone/iPad (Bluetooth HID; al conectarse se oculta el teclado en pantalla), Windows y Mac. Cuidados prácticos (conocimiento general, no fuente primaria):
  - Configurar el lector con la distribución de teclado correcta (EE. UU. vs. "Español Latinoamérica"); si no, los símbolos y algunos dígitos salen cambiados.
  - Mantener el foco en un campo de búsqueda, o escuchar `keydown` global y detectar ráfagas rápidas terminadas en Enter.
  - En iOS, un lector Bluetooth emparejado como teclado esconde el teclado en pantalla, lo que afecta la entrada manual.
  - En Chrome escritorio también existe WebHID para lectores en modo HID-POS (librería `@point-of-sale/webhid-barcode-scanner`), pero no hace falta.

## 4. Compartir un PDF o una imagen por WhatsApp

- **Web Share con archivos**: Chrome Android 76+, Samsung Internet 11+, Safari macOS/iOS 14+, Chrome Windows/ChromeOS 89+, Chrome macOS 128+. **No** está en Firefox (tampoco Android, según BCD) ni en WebView de Android, lo que importa si después se usa Capacitor: ahí se necesita `@capacitor/share`. PDF e imágenes (png/jpg/webp) están en la lista de tipos permitidos. Hay que llamar siempre a `navigator.canShare({files})` antes, y `share()` debe ejecutarse dentro de un gesto del usuario (un toque). [BCD Navigator.share][bcd-nav], [MDN share][mdn-share], [caniuse web-share][ciu-share]
- **Flujo**: generar el PDF o PNG del ticket en el navegador (jsPDF o canvas), sin conexión si hace falta → `navigator.share({ files: [pdf] })` → hoja de compartir del sistema → WhatsApp → elegir el contacto. No hay forma web de abrir WhatsApp ya con el archivo y el contacto elegidos: `https://wa.me/502XXXXXXXX?text=...` solo lleva texto. Una alternativa sin archivo: subir el ticket y mandar por `wa.me` el **enlace** al ticket, aunque eso requiere conexión.
- **Problemas conocidos**: en iOS, al compartir archivo + texto, el texto puede perderse (WebKit bug 251500, abierto desde 2023, sin verificar si sigue igual). Hay reportes de WhatsApp que recibe solo el texto y no el PDF (foro de Ionic). Samsung Internet ha fallado con PDF en algunos reportes. Recomendación: compartir **solo el archivo**, o mandar el texto en un segundo `share()`. [WebKit 251500][wk-251500], [Ionic forum][ionic-wa], [Samsung forum][samsung-share]
- **Escritorio**: en Windows la hoja de compartir lista WhatsApp Desktop si está instalado (no verificado). En Mac, la hoja de compartir de Safari/Chrome. Alternativa en computadora: descargar el PDF y adjuntarlo en WhatsApp Web.

## Incertidumbres señaladas

1. **Web Serial en Android, Chrome 148**: BCD dice que el soporte es completo desde 148, mientras que caniuse sigue anotando "solo Bluetooth RFCOMM" y blink-dev dice que el USB serie depende de que Android lo exponga (Android 17). No pude abrir developer.chrome.com (bloqueado en este entorno). **Hay que probarlo en un dispositivo.** Para impresoras Bluetooth clásicas, RFCOMM sí está confirmado desde Chrome 138.
2. **Regla de 7 días en las PWA instaladas de iOS**: la documentación oficial dice que la web app tiene su propio contador y que `persist()` excluye del desalojo, pero hay reportes de pérdidas. No pude abrir webkit.org directamente (bloqueado); usé MDN (fuente en GitHub) y resultados de búsqueda que citan el blog de WebKit.
3. **Cuántas impresoras baratas que se venden en Guatemala son BLE** (vs. solo Bluetooth clásico): no verificado. Solo encontré un precio guatemalteco (Sigma, Q399, Pacifiko). Disponibilidad y precio de Xprinter/3nStar/GOOJPRT en Guatemala sin confirmar.
4. **Formato del enlace `rawbt:`** y comportamiento actual de RawBT: no verifiqué la documentación oficial (rawbt.ru bloqueado); solo hay evidencia indirecta (proyectos en GitHub).
5. **Epson ePOS SDK desde Safari iOS 26/27**: la release note v2.27 solo lista hasta iOS 16.0. Es probable que funcione, pero no está verificado, igual que el manejo del certificado HTTPS en iPhone.
6. **AirPrint en térmicas actuales de Star** (TSP143IV, mC-Print3): no confirmado. Solo está documentado para TSP654II/TSP650II/TSP800II AirPrint.
7. **App de Epson para iOS por esquema de URL** (TM Print Assistant): no verifiqué que siga disponible.
8. **Restricción de iOS a Bluetooth clásico sin MFi para apps nativas**: es conocimiento general, no verificado en este ticket. Si se decide Capacitor para iPhone, hay que confirmarlo y elegir impresoras BLE o MFi (p. ej. Star SM-L200, Epson TM-P20II).
9. **Situación de las PWA en la UE en 2026**: no hay información posterior a la reversión de 2024. Es irrelevante para Guatemala.
10. **WhatsApp Desktop como destino de Web Share en Windows**: no verificado.

## Fuentes

Fuentes primarias consultadas directamente (datos crudos en GitHub):
- [ciu-bt]: https://github.com/Fyrd/caniuse/blob/main/features-json/web-bluetooth.json (caniuse, datos al 2026-12-12)
- [ciu-usb]: https://github.com/Fyrd/caniuse/blob/main/features-json/webusb.json
- [ciu-serial]: https://github.com/Fyrd/caniuse/blob/main/features-json/web-serial.json
- [ciu-share]: https://github.com/Fyrd/caniuse/blob/main/features-json/web-share.json
- [ciu-bs]: https://github.com/Fyrd/caniuse/blob/main/features-json/background-sync.json
- [ciu-sw]: https://github.com/Fyrd/caniuse/blob/main/features-json/serviceworkers.json
- [ciu-idb]: https://github.com/Fyrd/caniuse/blob/main/features-json/indexeddb2.json
- [bcd-barcode]: https://github.com/mdn/browser-compat-data/blob/main/api/BarcodeDetector.json (MDN BCD 8.1.x)
- [bcd-nav]: https://github.com/mdn/browser-compat-data/blob/main/api/Navigator.json (`share`, `canShare`, `data_files_parameter`)
- [bcd-sm]: https://github.com/mdn/browser-compat-data/blob/main/api/StorageManager.json
- [bcd-sync]: https://github.com/mdn/browser-compat-data/blob/main/api/SyncManager.json
- [bcd-serial]: https://github.com/mdn/browser-compat-data/blob/main/api/Serial.json
- [mdn-quota]: https://github.com/mdn/content/blob/main/files/en-us/web/api/storage_api/storage_quotas_and_eviction_criteria/index.md (https://developer.mozilla.org/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria)
- [mdn-share]: https://github.com/mdn/content/blob/main/files/en-us/web/api/navigator/share/index.md
- [wb-status]: https://github.com/WebBluetoothCG/web-bluetooth/blob/main/implementation-status.md
- [wk-pos]: https://github.com/WebKit/standards-positions (summary.json: Web Bluetooth, WebUSB, Web Serial, Background Sync = oppose; Shape Detection = support)
- [niels-bt]: https://github.com/NielsLeenheer/WebBluetoothReceiptPrinter (README y `src/main.js`: perfiles de dispositivos)
- [niels-usb]: https://github.com/NielsLeenheer/WebUSBReceiptPrinter (README: limitación en Windows)
- [niels-serial]: https://github.com/NielsLeenheer/WebSerialReceiptPrinter
- [odoo-printers]: https://github.com/odoo/documentation/blob/19.0/content/applications/sales/point_of_sale/hardware_network/receipt_printers.rst
- [odoo-lna]: https://github.com/odoo/documentation/blob/19.0/content/applications/sales/point_of_sale/hardware_network/pos_lna.rst
- [odoo-ssc]: https://github.com/odoo/documentation/blob/19.0/content/applications/sales/point_of_sale/hardware_network/epos_ssc.rst
- [npm-cap]: https://registry.npmjs.org/-/v1/search?text=capacitor+thermal+printer (y `@capacitor-community/bluetooth-le`, `@capacitor/share`, `@capacitor-mlkit/barcode-scanning`)
- [npm-bd]: https://www.npmjs.com/package/barcode-detector
- [qz]: https://www.npmjs.com/package/qz-tray

Fuentes vistas solo por medio de un buscador (no se pudo abrir el host desde este entorno):
- [wk-storage]: https://webkit.org/blog/14403/updates-to-storage-policy/
- [wk-wwdc25]: https://webkit.org/?p=16993 (News from WWDC25) y https://webkit.org/blog/17333/webkit-features-in-safari-26-0/
- [heise-ios26]: https://heise.de/-10749652
- [wk-237350]: https://bugs.webkit.org/show_bug.cgi?id=237350
- [wk-251500]: https://bugs.webkit.org/show_bug.cgi?id=251500
- [chrome-148]: https://developer.chrome.com/release-notes/148
- [blink-serial]: https://groups.google.com/a/chromium.org/g/blink-dev/c/HBJ-uYFvkpM
- [mr-eu]: https://www.macrumors.com/2024/03/01/apple-walks-back-decision-to-disable-eu-web-apps/
- [epson-sdk]: https://download4.epson.biz/sec_pubs/pos/reference_en/epos_js/index.html y release notes v2.27.0 (https://download3.ebz.epson.net/dsc/f/03/00/15/16/08/912403dcd72ccb22fc13f41eec229b35e2a1ea9c/ov_ePOS_SDK_JavaScript_v2.27.0.pdf)
- [star-ios]: https://star-emea.com/ios-receipt-printers/
- [star-airprint]: https://appleinsider.com/articles/17/11/14/star-micronics-announces-first-airprint-certified-point-of-sale-receipt-printer
- [passprnt]: https://apps.apple.com/us/app/id979827520
- [bluefy]: https://apps.apple.com/app/id1492822055
- [rawbt-apk]: https://www.apkmirror.com/apk/402d/rawbt-print-service
- [rawbt-ionic]: https://github.com/qhoirulanwar/ionic4-print-rawbt
- [open-escpos]: https://github.com/farminos/open-escpos-print-service
- [ionic-wa]: https://forum.ionicframework.com/t/for-capacitor-share-5-0-6-share-on-whatsaap-is-not-working-after-the-latest-2-23-17-80-whatsapp-update-it-was-working-before-the-update/236091
- [samsung-share]: https://forum.developer.samsung.com/t/navigator-share/30800
- [pacifiko]: https://pacifiko.com/compras-en-linea/impresora-termica-para-tickets-58mm-mobile-sigma-usb-bluetooth&pid=MWVhY2QxOT
- [ml-pt210]: https://www.mercadolibre.com.co/shorts/clips/k821cb/impresora-bluetooth-goojprt-pt-210-monocromatica-negra
- [3nstar]: https://www.zegucom.com.mx/productos/RPT001/files/ficha.pdf

Hosts bloqueados en este entorno: webkit.org, developer.chrome.com, developer.mozilla.org (se usó su fuente en GitHub), web.dev, chromestatus.com, caniuse.com (se usaron sus datos en GitHub), rawbt.ru, odoo.com (se usó su fuente en GitHub).
