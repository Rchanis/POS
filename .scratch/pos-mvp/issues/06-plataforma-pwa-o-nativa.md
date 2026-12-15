# Plataforma: PWA o app nativa

Type: grilling
Status: resolved
Blocked by: 04, 05

## Question

Con lo que se decida sobre el funcionamiento sin internet y lo que permiten los navegadores, ¿se construye el MVP como app web instalable (PWA), como app nativa o híbrida (por ejemplo, Capacitor o React Native), o una combinación? Considerar los costos de publicar en las tiendas de apps, la impresión en iPhone y el esfuerzo de mantener una sola base de código.

## Answer

Resuelto por conversación con el Dueño del proyecto (15/12/2026). Base: ticket 04 (qué funciona sin internet) y ticket 05 (capacidades del navegador). La decisión técnica queda en `docs/adr/0001-app-flutter-en-vez-de-pwa.md`.

**Plataforma**: el MVP se construye como **app nativa con Flutter**, con una sola base de código para celular, tablet y computadora. Se descartaron la PWA (no imprime en iPhone y sus datos locales pueden borrarse) y la PWA envuelta con Capacitor (menos fluida, con el mismo costo de tiendas). Pesaron la fluidez, los pocos errores y la batería, y que en un POS lo crítico es vender sin internet e imprimir.

**Plataformas y entrega**

- **Lanzamiento**: Android y Windows. iPhone/iPad y Mac salen después, con el mismo código.
- **Android**: se instala y actualiza desde Google Play.
- **Windows**: se instala y actualiza desde Microsoft Store (gratis para cuentas individuales desde septiembre de 2025).
- **iPhone/iPad y Mac**, cuando salgan: App Store, con la cuenta de Apple de USD 99 al año.
- **Correcciones**: salen por las tiendas. En el MVP no se usa "code push" (Shorebird u otros); se revisa si la demora de revisión de las tiendas resulta un problema real.
- **Sin versión web**: el Dueño usa la misma app en su celular o computadora para todo, reportes incluidos.

**Hardware**

- **Impresión**: directa desde la app por Bluetooth (clásico y BLE), USB o red, en Android y Windows. En iPhone, solo impresoras BLE, de red o MFi, porque iOS no permite Bluetooth clásico sin certificación MFi (pendiente de verificar). Si no hay impresora compatible, la Caja comparte el Ticket por WhatsApp o PDF.
- **Navegador**: deja de importar, porque no hay versión web.
- **Prueba de impresoras**: no se hace antes de cerrar el mapa. Se prueban 2 o 3 modelos baratos que se venden en Guatemala durante el desarrollo, para confirmar Bluetooth clásico o BLE, tildes y ñ, y el ancho de 32/48 columnas.

**Sin internet**: las reglas del ticket 04 no cambian. El servidor sigue siendo la fuente de verdad y los datos de la Caja, una copia con la cola de Ventas pendientes. Lo que mejora es que la base local de la app nativa no la borra el sistema, ni siquiera en iPhone, así que baja el riesgo de perder Ventas o Comprobantes de pago.

**Multiidioma**: la app está preparada desde el inicio para varios idiomas, aunque el MVP sale solo en español.

- Todos los textos de la pantalla y los textos fijos del Ticket se escriben como traducibles, nunca directamente en el código.
- Fechas, números y moneda se muestran según la configuración regional del Negocio (Guatemala: quetzales, `Q1,234.50`, día/mes/año).
- Los datos que escribe el Negocio (nombres de Productos, categorías, Clientes) no se traducen.
- La leyenda "no es una factura" depende del país y no solo del idioma.

**Costos de tiendas**: Google Play USD 25 una vez; Microsoft Store gratis; Apple USD 99 al año cuando salga iPhone/Mac.
