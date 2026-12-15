# Reglas del Fiado

Type: grilling
Status: resolved
Blocked by: —

## Question

¿Cómo funciona el Fiado en el MVP? Definir: qué datos mínimos del Cliente se piden, si hay un límite de Saldo por Cliente, quién puede fiar (¿también el Cajero?), cómo se registra un Abono, si un Abono se aplica a Ventas específicas o al Saldo total, qué ve el Cliente (estado de cuenta por WhatsApp) y qué pasa al anular una Venta fiada.

## Comments

- Del ticket 04 (Qué funciona sin internet): se puede fiar y recibir Abonos sin conexión, solo a Clientes ya registrados. Sin conexión el Saldo se muestra con su fecha; si aquí se decide un límite de Fiado, se revisa contra el Saldo conocido y, si al sincronizar resulta excedido, se avisa al Dueño (no se bloquea).

## Answer

Resuelto por conversación con el Dueño del proyecto (15/12/2026). Base: ticket 04 (Fiado y Abonos sin conexión solo a Clientes registrados) y ticket 13 (NIT/CUI opcional para facturar).

**Cliente**

- Para registrarlo se piden **nombre y teléfono**, obligatorios. NIT/CUI y una nota libre son opcionales.
- El **Cajero puede registrar Clientes** (con conexión, ticket 04).
- Se permite **el mismo teléfono en dos Clientes**, con el aviso "Ya existe un Cliente con este teléfono. ¿Es el mismo?".
- **No se puede borrar un Cliente con Saldo** distinto de cero: solo se le quita "Puede fiar". Un Cliente con Saldo en cero se puede desactivar, y su historial se conserva.

**Quién puede fiar**

- Solo se fía a Clientes con la casilla **"Puede fiar"**, que **solo activa el Dueño**.
- El **Cajero puede vender al Fiado y recibir Abonos** de esos Clientes. No puede activar el Fiado de un Cliente ni cambiar su Límite de Fiado.
- Si llega un Cliente nuevo que pide fiado, el Dueño lo activa en el momento, con la misma autorización del bloqueo (ver abajo).

**Límite de Fiado**

- Es **opcional por Cliente** y está vacío por defecto.
- Un **ajuste del Negocio** decide qué pasa al pasarlo: **"avisar"** (por defecto) o **"bloquear"**.
- **Sin conexión siempre solo avisa**: se revisa contra el Saldo conocido, y si al sincronizar resulta excedido se avisa al Dueño (ticket 04).
- Cuando bloquea, solo frena **la parte fiada que pasa del límite**: el resto se puede cobrar de contado o con otro método.
- El **Dueño puede autorizar en el momento** que la Venta pase. La Venta queda marcada "autorizada sobre el límite". Cómo autoriza (por ejemplo, con PIN) se decide en el ticket 12.

**Fiado en la Venta**

- "Fiado" es **un método de pago más y se combina con los otros**: si de Q120 paga Q50, los Q70 van al Saldo.
- El Ticket de una Venta fiada muestra lo fiado y el **Saldo nuevo**.

**Abonos**

- Se aplican **al Saldo total**, no a Ventas específicas.
- Se registran con un botón **"Abono"** en la caja y en la ficha del Cliente: monto y método de pago, con las mismas reglas de Comprobante de pago del ticket 04.
- Se imprime o se comparte un **Ticket de Abono** con el Saldo anterior, el monto abonado y el Saldo nuevo, numerado en la serie de la Caja.
- **Con conexión no se acepta un Abono mayor que el Saldo**: el Cajero da vuelto. Sin conexión se revisa contra el Saldo conocido. Si al sincronizar el Saldo queda negativo, pasa a Saldo a favor y se avisa al Dueño.

**Estado de cuenta**

- Los movimientos (Fiados, Abonos, anulaciones y devoluciones) se muestran en orden, con el Saldo después de cada uno.
- Botón **"Enviar estado de cuenta"** en la ficha del Cliente: lo comparte **por WhatsApp como mensaje de texto** con el nombre del Negocio, el Saldo actual con su fecha y los movimientos desde la última vez que el Saldo quedó en cero (máximo 90 días). Si la lista es muy larga, solo van el Saldo y los últimos 10 movimientos.
- Sin portal para el Cliente ni recordatorios automáticos en el MVP.

**Anular o devolver una Venta fiada**

- Se **resta lo fiado del Saldo** con un movimiento visible en el estado de cuenta: no se borra nada.
- Si el Saldo queda negativo, se muestra como **Saldo a favor**, que solo se usa en la próxima compra al Fiado de ese Cliente. Cómo se devuelve el efectivo se decide en el ticket 11.

**Pantalla "Fiados" (Dueño)**

- Lista los Clientes con Saldo, ordenados por monto, con los días desde su último Abono y una marca en los que pasaron su Límite de Fiado. El resto de los reportes queda en la fog de Reportes.

**Glosario**: se agregaron **Límite de Fiado**, **Saldo a favor**, **Estado de cuenta** y **Ticket de Abono** en `CONTEXT.md`, y se ajustó **Cliente**.

**Afecta a otros tickets**: corte de caja (10), anulaciones y devoluciones (11) y permisos (12); se dejó un comentario en cada uno.
