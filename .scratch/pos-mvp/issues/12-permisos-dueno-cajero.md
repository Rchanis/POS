# Permisos detallados de Dueño y Cajero

Type: grilling
Status: open
Blocked by: 08, 10, 11

## Question

Con las reglas de Fiado, corte de caja y anulaciones ya decididas, ¿qué puede hacer exactamente un Cajero y qué queda reservado al Dueño? ¿Hacen falta permisos configurables por Cajero o bastan dos roles fijos? ¿Cómo autoriza el Dueño en el momento una acción restringida (por ejemplo, con un PIN)? Ya decidido en el ticket 13: marcar Ventas como "facturadas" es acción del Dueño.

## Comments

- Del ticket 08 (Reglas del Fiado): el Cajero registra Clientes, vende al Fiado y recibe Abonos solo de Clientes con "Puede fiar". Solo el Dueño activa "Puede fiar", fija el Límite de Fiado y elige si al pasarlo se avisa o se bloquea. El Dueño autoriza en el momento una Venta que pasa el límite bloqueado y la activación del Fiado de un Cliente nuevo: falta decidir aquí cómo (por ejemplo, con PIN).
- Del ticket 09 (Reglas de inventario): el Cajero registra Entradas solo con Cantidades (sin ver ni escribir Costo) y captura conteos a ciegas que quedan "por revisar". Solo el Dueño aplica Ajustes y conteos, anula Entradas, cambia el Costo a mano, completa "Entradas sin costo", fija el Mínimo y solicita o programa conteos. El Cajero ve Cantidades en el historial del Producto, nunca el Costo ni el margen.
- Del ticket 10 (Corte de caja): el Cajero abre y corta el Turno, registra Entradas y Salidas de efectivo y ve el resultado del cuadre (cuadra, faltante o sobrante) después de contar a ciegas. Solo el Dueño agrega notas a un corte cerrado; nadie lo edita.
- Del ticket 11 (Anulaciones y devoluciones): solo el Dueño anula Ventas y registra Devoluciones. El Cajero puede iniciarlas en la caja (busca la Venta y elige las líneas) y el Dueño autoriza en el momento: falta decidir aquí cómo. El Dueño también marca hechos los pendientes "Anular FEL" o "Nota de crédito" en "Para facturar".
