# App nativa con Flutter en vez de PWA

El POS se construye como app nativa con Flutter (Android y Windows primero; iPhone/iPad y Mac después, con el mismo código) y no como app web instalable (PWA). Se eligió Flutter porque en un POS lo crítico es vender sin internet e imprimir: una PWA no puede imprimir en térmica desde iPhone, en iPhone el sistema puede borrar sus datos locales, y en otros navegadores que no sean Chrome o Edge tampoco imprime. Flutter, en cambio, guarda en una base local duradera e imprime por Bluetooth, USB o red, y además rinde más parejo en celulares Android baratos. El costo aceptado: publicar en tiendas (Google Play, Microsoft Store y App Store), correcciones más lentas por la revisión de las tiendas y no tener versión web.

## Considered Options

- **PWA**: actualizaciones al instante y sin tiendas, pero no imprime en iPhone y sus datos locales son frágiles (ticket 05).
- **PWA + Capacitor**: imprime en iPhone, pero es menos fluida que Flutter y tiene casi el mismo costo de tiendas.
- **Flutter** (elegida).
