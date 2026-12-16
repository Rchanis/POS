# Mapa: MVP del POS para negocios pequeños

Labels: wayfinder:map

## Destination

La especificación del MVP de un punto de venta SaaS genérico para negocios pequeños en Guatemala (tiendas, ferreterías, carnicerías, comida), sin facturación certificada (FEL), lista para pasar a desarrollo y dividirse en tickets.

## Notes

- Dominio: punto de venta y control de inventario para negocios pequeños de 1 a 3 personas. Diseño genérico (no pensado para un solo giro), pero la ferretería es la prueba difícil: vender tubo por metro, clavo por libra y llave por pieza.
- Vocabulario: usar los términos de `CONTEXT.md` (Negocio, Cliente, Venta, Ticket, Factura, Unidad de medida, Cantidad, Existencias, Entrada, Ajuste, Fiado, Saldo, Abono…).
- Skills a consultar: `grilling` + `domain-modeling` en tickets de conversación; `prototype` en tickets de prototipo; `research` en tickets de investigación.
- Preferencias: "configurable pero sencillo". Ante la duda, menos opciones. Debe funcionar en celular, tablet y computadora. Todo texto de pantalla y del Ticket es traducible (multiidioma desde el inicio; el MVP sale en español).
- Ya decidido al trazar el mapa:
  - País de lanzamiento: Guatemala.
  - El MVP no emite Factura: el Negocio la emite fuera del POS y el POS le facilita los datos y el seguimiento. La Venta queda preparada para certificarse después (ver ticket 13).
  - La Cantidad admite decimales y la Unidad de medida es configurable.
  - El MVP incluye conversión entre la unidad en que se compra y la unidad en que se vende.
  - Debe poder vender sin internet.
  - Incluye Fiado simple (Saldo y Abonos).
  - Usuarios: Dueño y Cajeros con permisos básicos.
  - Inventario del MVP: descuento automático de Existencias, Entradas, alertas de existencias bajas, Ajustes, Costo y margen.
  - Alta y cobro de Negocios a mano.
  - Hardware: lector de código de barras e impresora térmica; Ticket compartible por WhatsApp o PDF.
  - Configurable: logo y nombre en el Ticket, Unidades de medida, categorías, métodos de pago y el diseño de la pantalla.

## Decisions so far

- [Qué exige Guatemala para vender sin factura y qué guardar para emitir FEL después](issues/01-requisitos-guatemala-sin-factura.md): por ley hay que facturar (FEL) todas las ventas, salvo que el Pequeño Contribuyente puede juntar las menores de Q50 en una factura diaria; el IVA del 12 % va incluido en el precio; lista de campos que deben guardar la Venta y el Negocio. Reabre el alcance: ver el ticket 13.
- [¿La FEL sigue fuera del MVP?](issues/13-fel-dentro-o-fuera-del-mvp.md): sí, pero será el primer mapa después del MVP. El Ticket lleva la leyenda fija "no es una factura" y el Dueño confirma ese aviso al darse de alta. El precio siempre incluye impuestos. Se aceptan los dos Regímenes. Por defecto se vende a CF, con NIT opcional y un aviso desde Q2,500. La pantalla "Para facturar" permite marcar cada Venta como facturada. Plazo para certificar: 10 días.
- [Qué permite un navegador en el celular: sin conexión e impresoras térmicas](issues/05-capacidades-navegador-movil.md): una PWA funciona sin conexión en todo lado (en iPhone los datos locales pueden borrarse, así que solo sirven como caché y cola); imprime en térmica desde la web en Android y computadoras, pero en iPhone no, salvo AirPrint, impresoras de red o una app nativa.
- [Modelo de unidades de medida y conversión compra/venta](issues/02-modelo-unidades-y-conversion.md): una Unidad base fija por Producto para Existencias y Costo; Unidad de almacén opcional para ver y contar ("3 cajas y 12 lb"); Presentaciones con Equivalencia, precio propio y código de barras; unidades estándar predefinidas y propias del Negocio; hasta 3 decimales según la unidad; venta por monto; la Entrada usa cualquier unidad del Producto y corrige la Equivalencia real.
- [Prototipo: dar de alta un producto con conversión](issues/03-prototipo-alta-producto.md): asistente de 7 pasos personalizados para el primer ingreso y pantalla de frases con vista de caja para editar; solo nombre, Unidad base y precio son obligatorios; Costo preguntado por la unidad en que llega; Existencias iniciales opcionales; se agrega el quintal (100 lb).
- [Qué funciona sin internet](issues/04-alcance-sin-internet.md): sin conexión se vende (contado y Fiado a Clientes registrados), se reciben Abonos y se entrega el Ticket; lo demás pide conexión. Sin límite de tiempo, aviso a las 24 h. Se vende en negativo. La Venta conserva el precio cobrado. Cada Caja numera sus Tickets. Primer uso e inicio de sesión con internet, luego PIN. Comprobante de pago configurable por método de pago.
- [Plataforma: PWA o app nativa](issues/06-plataforma-pwa-o-nativa.md): app nativa con Flutter, un solo código. Sale primero en Android (Google Play) y Windows (Microsoft Store); iPhone/iPad y Mac después. Imprime directo por Bluetooth, USB o red. Sin versión web ni code push en el MVP. Las reglas sin internet del ticket 04 no cambian. Preparada para varios idiomas desde el inicio; el MVP sale en español.
- [Reglas del Fiado](issues/08-reglas-fiado.md): Cliente con nombre y teléfono obligatorios; solo el Dueño activa "Puede fiar" y el Límite de Fiado opcional, que avisa o bloquea según un ajuste del Negocio (sin conexión solo avisa) y el Dueño puede autorizar al momento. El Cajero fía y recibe Abonos. Fiado combinable con otros métodos de pago. Abonos al Saldo total con Ticket de Abono. Estado de cuenta por WhatsApp en texto. Anular resta del Saldo, con Saldo a favor. Pantalla "Fiados" para el Dueño.
- [Reglas de inventario](issues/09-reglas-inventario.md): Costo promedio por Unidad base, guardado en cada Venta y Ajuste. Entradas de varias líneas con Costo opcional; el Cajero registra solo Cantidades y el Dueño completa el Costo. Ajustes solo del Dueño con motivos fijos. Conteos parciales a ciegas, que el Dueño revisa y puede pedir o programar (una vez, semanal o mensual). Mínimo opcional por Producto. Productos sin Existencias para comida preparada y servicios.
- [Corte de caja](issues/10-corte-de-caja.md): Turno por Caja con Fondo inicial; sin Turno no se vende. El Cajero abre y corta, también sin conexión. Efectivo contado a ciegas contra el esperado, con faltante o sobrante guardado; los demás métodos solo se totalizan; Abonos en su línea; lo fiado aparte. Entradas y Salidas de efectivo con motivo. Lo que se queda en la Caja pasa al siguiente Turno. Corte no editable, con nota del Dueño, y Ticket de corte imprimible.
- [Prototipo: pantalla de caja y opciones de diseño](issues/07-prototipo-pantalla-caja.md): dos Diseños de caja que el Dueño elige por Caja, Botones con foto (con buscador y Escanear) y Lista con buscador; el lector de código funciona en ambos; el teclado de Cantidad o Monto queda en la hoja de Cantidad; Venta en curso a un lado en tablet y compu, abajo en celular; pocos ajustes por diseño.
- [Anulaciones y devoluciones](issues/11-anulaciones-y-devoluciones.md): Anulación de la Venta entera solo mientras su Turno siga abierto; Devolución total o parcial sin plazo duro (aviso a los 30 días). Solo el Dueño, con conexión y motivo. Cada línea devuelta regresa a Existencias al Costo guardado o va a merma. Lo devuelto resta primero lo fiado; el resto por el mismo método o como Saldo a favor. La Devolución sale del Turno actual con Ticket de devolución. Aviso y pendiente en "Para facturar" si la Venta estaba facturada.
- [Permisos de Dueño y Cajero](issues/12-permisos-dueno-cajero.md): dos roles fijos, varios Dueños posibles. El Cajero pide Autorización del Dueño (PIN del Dueño en la misma Caja, también sin conexión) para anular, devolver, pasar el Límite de Fiado bloqueado, activar el Fiado de un Cliente nuevo y cambiar un precio; lo demás del Dueño solo con su sesión. PIN de 4 dígitos con bloqueo tras 5 intentos. Dispositivo "Solo administrar" que no es Caja. Casilla "Precio al vender" para que el Cajero ponga el precio, con sugerido y nota en la línea.
- [Reportes del Dueño](issues/14-reportes-del-dueno.md): cinco reportes solo para el Dueño, con conexión y en cualquier dispositivo: Resumen de ventas (Ventas netas, desglose por método de pago con el Fiado como uno más, Abonos aparte), Productos más vendidos, Ganancia (sin contar líneas sin Costo), Cortes de caja con faltantes por Cajero, y Anulaciones y Devoluciones. Filtros por Caja y Cajero; la Devolución resta en su fecha. Excel y WhatsApp en texto. Resumen diario como notificación de la app a cada Dueño.
- [Carga inicial del catálogo](issues/15-carga-inicial-catalogo.md): tres formas: Importación de catálogo desde .xlsx o .csv, Alta rápida escaneando y el asistente del ticket 03; sin plantillas por giro. Planilla con una fila por forma de venta (la fila sin Equivalencia es la Unidad base), Costo y Existencias en Unidad base; las Existencias nuevas entran como Entrada inicial. Solo el Dueño, con conexión. Vista previa obligatoria; se importan las filas buenas y se descargan las malas. Duplicados por código o nombre: actualizar o saltar, sin tocar Existencias. Sin deshacer. Exportar en el mismo formato. Lista "Por completar". Alta rápida del Cajero al vender solo si el Dueño la enciende, con Autorización del Dueño.
- [Alta de un Negocio nuevo](issues/16-alta-negocio-nuevo.md): lo creamos a mano en un panel interno y el Dueño recibe un enlace. Guía de inicio con cinco pasos obligatorios: nombre y Régimen, aviso "no emite facturas", PIN del Dueño, registrar la Caja con su Diseño de caja y abrir el primer Turno (Fondo inicial Q0 válido). Lo demás se salta y queda en Primeros pasos: Productos (se puede vender con Alta rápida desde la Venta), NIT, logo, impresora y Cajeros (solo nombre y PIN). Arranca vacío con Efectivo, Tarjeta, Transferencia y Fiado. El Régimen se puede cambiar y aplica desde ese momento. Lo de dejar de pagar va al ticket 17.
- [Respaldo y seguridad de los datos](issues/17-respaldo-y-seguridad-datos.md): Dueño con correo y contraseña (o Google) y aviso por dispositivo nuevo; Cajero solo con nombre y PIN; Dueño titular solo cambia por soporte. Pantalla Dispositivos con Dar de baja; las Ventas sin subir de un dispositivo perdido se pierden, las que suben tarde valen. Reemplazar Caja con serie nueva y Corte forzado del Turno abierto. Exportar todo a Excel. Sin pago: 10 días de gracia, Solo consulta 90 días y borrado. Respaldo diario de 30 días. Base de datos intercambiable detrás de una API y repositorios propios (ADR 0002).

## Not yet specified

- **Planes y precios**: precio en quetzales, cuántos Usuarios incluye cada plan, qué límites tiene. Depende del costo de la plataforma. Es una decisión de negocio que no bloquea la especificación del MVP.

Pasaron a tickets el 16/12/2026: Reportes (14), Carga inicial del catálogo (15), Alta de un Negocio nuevo (16) y Respaldo y seguridad de los datos (17).

## Out of scope

- Certificar Facturas (FEL) desde el POS: será el primer mapa después del MVP ([ticket 13](issues/13-fel-dentro-o-fuera-del-mvp.md)). En el MVP, el Negocio factura fuera del POS.
- Varias sucursales por Negocio: el MVP es una sola sucursal.
- Proveedores y órdenes de compra.
- Cobro automático de la suscripción (pasarela de pagos, planes de autoservicio).
- Balanza conectada y gaveta de dinero.
- Campos personalizados por Producto.
- Aprobación a distancia desde el celular del Dueño: en el MVP la Autorización del Dueño es con su PIN en la misma Caja ([ticket 12](issues/12-permisos-dueno-cajero.md)).
