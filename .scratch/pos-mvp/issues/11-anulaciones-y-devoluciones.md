# Anulaciones y devoluciones

Type: grilling
Status: open
Blocked by: —

## Question

¿Cómo se anula una Venta y cómo se registra una devolución, total o parcial? Definir: si la devolución regresa el producto a Existencias o va a merma, cómo se devuelve el dinero (efectivo o Saldo de Fiado), si hay un plazo límite y cómo se reflejan en el corte de caja y en los reportes. Considerar que una Venta puede estar marcada como "facturada" (con una FEL emitida fuera del POS, ver ticket 13): ¿qué avisa el POS al anularla o devolverla? En el futuro, la FEL también habría que anularla desde el POS.

## Comments

- Del ticket 04 (Qué funciona sin internet): anular una Venta pide conexión.
- Del ticket 08 (Reglas del Fiado): anular o devolver una Venta fiada resta lo fiado del Saldo con un movimiento visible (no se borra). Si el Saldo queda negativo, pasa a Saldo a favor, que solo se usa en la próxima compra al Fiado. Falta decidir aquí cómo se devuelve el efectivo de una Venta pagada en parte al Fiado y en parte de contado.
- Del ticket 09 (Reglas de inventario): cada línea vendida guarda el Costo del momento y el historial del Producto muestra anulaciones. Falta decidir aquí si la devolución que regresa a Existencias entra al Costo guardado en la Venta (sin tocar el Costo promedio) y, si va a merma, si se registra como Ajuste con motivo Merma o vencido.
- Del ticket 10 (Corte de caja): el corte es por Caja y por Turno, y cuadra el efectivo a ciegas: esperado = Fondo inicial + efectivo de Ventas + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo. Falta decidir aquí cómo entra al corte el dinero devuelto por una anulación o devolución (¿en qué Turno, el de la Venta o el actual?) y cómo se muestra en el Ticket de corte.
