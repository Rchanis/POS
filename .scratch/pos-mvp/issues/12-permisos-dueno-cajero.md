# Permisos detallados de Dueño y Cajero

Type: grilling
Status: resolved
Blocked by: 08, 10, 11

## Question

Con las reglas de Fiado, corte de caja y anulaciones ya decididas, ¿qué puede hacer exactamente un Cajero y qué queda reservado al Dueño? ¿Hacen falta permisos configurables por Cajero o bastan dos roles fijos? ¿Cómo autoriza el Dueño en el momento una acción restringida (por ejemplo, con un PIN)? Ya decidido en el ticket 13: marcar Ventas como "facturadas" es acción del Dueño.

## Comments

- Del ticket 08 (Reglas del Fiado): el Cajero registra Clientes, vende al Fiado y recibe Abonos solo de Clientes con "Puede fiar". Solo el Dueño activa "Puede fiar", fija el Límite de Fiado y elige si al pasarlo se avisa o se bloquea. El Dueño autoriza en el momento una Venta que pasa el límite bloqueado y la activación del Fiado de un Cliente nuevo: falta decidir aquí cómo (por ejemplo, con PIN).
- Del ticket 09 (Reglas de inventario): el Cajero registra Entradas solo con Cantidades (sin ver ni escribir Costo) y captura conteos a ciegas que quedan "por revisar". Solo el Dueño aplica Ajustes y conteos, anula Entradas, cambia el Costo a mano, completa "Entradas sin costo", fija el Mínimo y solicita o programa conteos. El Cajero ve Cantidades en el historial del Producto, nunca el Costo ni el margen.
- Del ticket 10 (Corte de caja): el Cajero abre y corta el Turno, registra Entradas y Salidas de efectivo y ve el resultado del cuadre (cuadra, faltante o sobrante) después de contar a ciegas. Solo el Dueño agrega notas a un corte cerrado; nadie lo edita.
- Del ticket 11 (Anulaciones y devoluciones): solo el Dueño anula Ventas y registra Devoluciones. El Cajero puede iniciarlas en la caja (busca la Venta y elige las líneas) y el Dueño autoriza en el momento: falta decidir aquí cómo. El Dueño también marca hechos los pendientes "Anular FEL" o "Nota de crédito" en "Para facturar".

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (cambio de Cajero con PIN; primer inicio de sesión con internet), ticket 07 (Diseño de caja por Caja), ticket 08 (Fiado), ticket 09 (inventario), ticket 10 (corte de caja), ticket 11 (Anulaciones y Devoluciones) y ticket 13 (marcar Ventas "facturadas" es del Dueño). Términos nuevos en `CONTEXT.md`: Autorización del Dueño y Precio al vender.

**Roles**

1. **Dos roles fijos**, Dueño y Cajero, sin casillas de permisos por Cajero. Lo que el Cajero no puede hacer, lo hace con Autorización del Dueño (punto 4).
2. **Varios Dueños**: un Negocio puede tener varios Usuarios Dueño con los mismos permisos (por ejemplo, esposos), siempre al menos uno. Cuántos Usuarios incluye cada plan sigue en la fog de **Planes y precios**.
3. El Dueño también vende: con sesión de Dueño hace todo sin pedir autorización.

**Autorización del Dueño**

4. **Cómo**: el Dueño escribe su PIN en la misma Caja. La acción queda hecha "por el Cajero, autorizada por el Dueño", sin cambiar de Usuario. Queda registrado quién la pidió y quién la autorizó.
5. **Sin conexión y en cualquier Caja**: el PIN de cada Dueño se baja a todas las Cajas al sincronizar, así autoriza en una Caja donde nunca inició sesión y sin internet. Las acciones que ya piden conexión (Anulación, Devolución) la siguen pidiendo.
6. **Qué acciones la permiten** (el Cajero las inicia y el Dueño autoriza):
   - Anulación y Devolución (ticket 11).
   - Vender sobre el Límite de Fiado cuando el Negocio lo tiene en "bloquear" (ticket 08).
   - Activar "Puede fiar" a un Cliente nuevo en el momento (ticket 08).
   - Cambiar el precio de una línea o dar descuento: la línea guarda el precio de lista, el cobrado y quién autorizó.
7. **Lo demás reservado al Dueño se hace solo con sesión de Dueño**, sin autorización al momento: Ajustes, aplicar Conteos, Costo, Entradas sin costo, Mínimo, catálogo y precios, configuración, Usuarios, "Para facturar", Fiados y Límites, notas al corte, reportes.
8. **Aprobación a distancia** (desde el celular del Dueño): fuera del MVP. Si el Dueño no está, la acción espera.

**Qué puede el Cajero sin autorización**

9. Abrir y cortar Turno, Entradas y Salidas de efectivo sin límite de monto (ticket 10).
10. Vender, también en negativo, al Fiado a Clientes con "Puede fiar", recibir Abonos y registrar Clientes (ticket 08).
11. Registrar Entradas solo con Cantidades, de Productos que ya existen, y capturar Conteos a ciegas (ticket 09).
12. Quitar líneas o vaciar la Venta en curso antes de cobrar, libre y sin registro: todavía no es una Venta. Después de cobrar ya es Anulación.
13. Poner el precio de los Productos con **Precio al vender** (puntos 21 a 25).
14. No crea ni edita Productos, Presentaciones ni precios. No ve Costo ni margen.

**Qué Ventas ve el Cajero**

15. Las del Turno abierto de su Caja, para reimprimir o compartir el Ticket y para iniciar una Anulación o Devolución. Una Venta de otro día la encuentra solo por número de Ticket, escaneo o Cliente, sin ver la lista completa. Nada de reportes.

**Usuarios y PIN**

16. Solo el Dueño crea, desactiva y reinicia el PIN de los Cajeros, y cambia toda la configuración (Diseño de caja, métodos de pago, Ticket, Límites de Fiado). Cada Usuario puede cambiar su propio PIN.
17. **PIN de 4 dígitos**, distinto entre Usuarios del mismo Negocio. Tras 5 intentos fallidos, ese Usuario queda bloqueado 5 minutos en esa Caja. Un Dueño que olvida su PIN lo recupera con su cuenta, con internet.
18. **Sin bloqueo por inactividad** en el MVP: hay un botón visible "Cambiar Usuario" que deja la Caja esperando PIN.
19. **Cambios sin conexión**: si el Dueño desactiva a un Cajero o le cambia el PIN, una Caja sin internet se entera al sincronizar. Lo que ese Cajero haya hecho mientras tanto queda a su nombre.

**Dispositivos**

20. Al iniciar sesión en un dispositivo, el Dueño elige **"Registrar como Caja"** o **"Solo administrar"**. Un dispositivo de solo administrar no abre Turno, no vende, no tiene serie de Tickets y no cuenta como Caja. Un Cajero solo entra en una Caja.

**Precio al vender** (pedido por Raul en esta conversación)

21. Casilla **"Precio al vender"** que el Dueño activa en cualquier Producto, independiente de "sin Existencias": sirve para un servicio ("instalación") y para un Producto con Existencias (un corte especial). No es un tipo de Producto nuevo.
22. **Precio sugerido opcional**, que aparece ya escrito y el Cajero cambia libremente, sin mínimo ni máximo. Sin sugerido, la caja pide el precio antes de agregar la línea y no acepta Q0.
23. Se escribe el **total de la línea**, con Cantidad 1 por defecto. Si el Producto lleva Existencias y la Cantidad no es 1, la caja calcula el precio unitario.
24. **Nota opcional en la línea**, que sale en el Ticket ("corte de 3 llaves", "flete a zona 7"), sin cambiar el nombre del Producto.
25. No necesita Autorización del Dueño ni marca especial: la Venta ya guarda quién la hizo y el precio cobrado. En los demás Productos, cambiar el precio sigue pidiendo Autorización (punto 6).

**Afecta a otros tickets**: complementa el alta de producto (03) con la casilla "Precio al vender" y el precio sugerido, y la pantalla de caja (07) con la hoja de precio y nota para esos Productos y el botón "Cambiar Usuario". Confirma que el Diseño de caja solo lo cambia el Dueño (07, punto 6).
