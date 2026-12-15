# Qué funciona sin internet

Type: grilling
Status: resolved
Blocked by: —

## Question

¿Qué operaciones deben funcionar sin conexión (vender, cobrar Fiado, registrar Entradas, crear Productos, ver reportes) y cuánto tiempo seguido? ¿Qué pasa con los conflictos al sincronizar, por ejemplo dos Cajeros que venden las últimas Existencias sin conexión, o un precio que cambió mientras otro dispositivo estaba desconectado? ¿Se permite vender aunque las Existencias queden en negativo?

## Answer

Resuelto por conversación con el Dueño del proyecto (15/12/2026). Base: ticket 05, los datos locales son caché y cola de Ventas, no la fuente de verdad.

**Qué funciona sin conexión**

- Buscar Productos y precios.
- Vender de contado y al Fiado (solo a Clientes ya registrados).
- Recibir Abonos.
- Cobrar con cualquier método de pago: el POS solo anota el método; el cobro con tarjeta lo hace el terminal del banco por su lado.
- Capturar el Comprobante de pago.
- Imprimir o compartir el Ticket.

**Qué pide conexión**: Entradas, Ajustes, crear o editar Productos y Clientes, reportes, configuración y anulaciones (detalle en el ticket 11).

**Reglas**

- **Tiempo**: sin límite duro. A las 24 horas sin sincronizar, aviso visible: "tienes X Ventas pendientes de subir".
- **Existencias negativas**: se permite vender aunque queden en negativo, con o sin conexión. Las Existencias negativas aparecen en la alerta de existencias bajas para que el Dueño haga un Ajuste. Si dos Cajas venden las últimas Existencias sin conexión, las dos Ventas valen.
- **Precio**: la Venta conserva el precio con que se cobró; no se recalcula al sincronizar.
- **Numeración**: cada Caja tiene su propia serie de Tickets (por ejemplo, "C1-0042"), fija desde que se imprime.
- **Fiado sin conexión**: no se bloquea. El Saldo se muestra con su fecha ("Saldo al 15/12 6:40 AM"). Si el ticket 08 define un límite de Fiado, se revisa contra el Saldo conocido y, si al sincronizar resulta excedido, se avisa al Dueño.
- **Usuarios**: la primera vez en una Caja hace falta internet para bajar catálogo, Clientes y configuración, y cada Usuario necesita conexión para su primer inicio de sesión en esa Caja. Después se cambia de Cajero sin conexión con un PIN corto.
- **Reportes**: si a alguna Caja le faltan Ventas por subir, el reporte lo avisa arriba ("Caja 2 sin sincronizar desde las 3:15 PM").

**Comprobante de pago**

- El Dueño lo configura por método de pago: no se pide, opcional u obligatorio.
- También elige qué se acepta para ese método: foto, número de referencia, o cualquiera de los dos.
- Se puede capturar sin conexión: la foto se guarda reducida en la Caja y sube después de la Venta. Si se pierde antes de subir (por ejemplo, iPhone borró los datos), la Venta queda marcada "comprobante pendiente".
- Solo el Dueño lo consulta, en el detalle de la Venta y con un filtro "Ventas sin comprobante". El Cajero solo lo captura.

**Glosario**: se agregaron Caja y Comprobante de pago a `CONTEXT.md`; la definición de Ticket pasa de "comprobante no fiscal" a "documento no fiscal".
