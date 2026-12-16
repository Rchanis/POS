# Anulaciones y devoluciones

Type: grilling
Status: resolved
Blocked by: —

## Question

¿Cómo se anula una Venta y cómo se registra una devolución, total o parcial? Definir: si la devolución regresa el producto a Existencias o va a merma, cómo se devuelve el dinero (efectivo o Saldo de Fiado), si hay un plazo límite y cómo se reflejan en el corte de caja y en los reportes. Considerar que una Venta puede estar marcada como "facturada" (con una FEL emitida fuera del POS, ver ticket 13): ¿qué avisa el POS al anularla o devolverla? En el futuro, la FEL también habría que anularla desde el POS.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (anular pide conexión; la Venta conserva el precio cobrado; cada Caja numera sus Tickets), ticket 08 (anular o devolver lo fiado resta del Saldo; Saldo a favor), ticket 09 (Costo guardado por línea; motivos de Ajuste), ticket 10 (Turno, cuadre a ciegas, corte no editable) y ticket 13 (Ventas marcadas "facturadas"). Términos nuevos en `CONTEXT.md`: Anulación y Devolución.

**Dos operaciones**

1. **Anulación**: deshace la Venta entera (error de captura o el Cliente se arrepintió al momento). La Venta queda marcada "anulada", no se borra, y todo regresa a Existencias sin preguntar. Siempre es de la Venta entera.
2. **Devolución**: el Cliente regresa uno o varios Productos, total o parcial, por línea y por Cantidad (1.5 m de los 6 m de tubo). La Venta sigue existiendo. Lo parcial siempre es Devolución.

**Quién, cuándo y dónde**

3. **Solo el Dueño** anula y registra Devoluciones. El Cajero puede iniciarlas en la caja (busca la Venta, elige líneas) y el Dueño autoriza en el momento; el cómo se decide en el ticket 12.
4. **Plazo**: la Anulación solo mientras siga abierto el Turno de la Venta; después, lo mismo se hace como Devolución total. La Devolución no tiene plazo duro, pero avisa si la Venta tiene más de 30 días (parámetro ajustable sin cambiar el diseño).
5. **Pide conexión**: las dos, porque tocan Saldo, Existencias y una Venta que puede ser de otra Caja. Solo se pueden anular o devolver Ventas que ya subieron.
6. **Motivo**: texto libre corto, obligatorio en las dos. Se ve en el detalle de la Venta, en el historial del Producto y en el Estado de cuenta si hubo Fiado.

**Encontrar la Venta**

7. El Ticket lleva un **código de barras con su número**, que se escanea con el mismo lector. También se puede escribir el número ("C1-0042"), buscar por Cliente o elegir de la lista de Ventas recientes. **No hay Devolución sin Venta**: si el Cliente no trae Ticket, se busca por fecha o por Cliente.

**Cuánto se devuelve**

8. El **precio cobrado** en esa línea, proporcional a la Cantidad devuelta. No se puede devolver más de lo vendido menos lo ya devuelto. Las Presentaciones se devuelven en la unidad en que se vendieron.
9. **Cambio de producto**: sin flujo especial; es una Devolución más una Venta nueva.

**Existencias y Costo**

10. En la Devolución, cada línea pregunta **"¿Regresa a Existencias?"**:
    - **Sí**: suma Existencias con el Costo guardado de esa línea, sin tocar el Costo promedio.
    - **No** (vencido, dañado): no suma Existencias y queda como pérdida con motivo Merma o vencido o Daño, valuada al Costo guardado, para que cuente en "Q350 en merma este mes".
11. Las dos operaciones aparecen en el historial del Producto (ticket 09).

**Dinero**

12. **Primero lo fiado**: si la Venta tuvo Fiado, lo devuelto se resta primero del Saldo (ticket 08). Ejemplo: Venta de Q120 con Q50 en efectivo y Q70 al Fiado; devuelve Q60 → Q60 menos al Saldo, no sale efectivo.
13. **Lo que sobra** se devuelve por el mismo método con que se pagó, con opción de cambiarlo a efectivo. Tarjeta y transferencia se devuelven fuera del POS; el POS solo lo anota con su método.
14. Si el Cliente tiene "Puede fiar", lo que sobra también se puede dejar como **Saldo a favor** en vez de devolver dinero.

**Corte de caja**

15. **Anulación**: afecta al Turno de la Venta (que sigue abierto, por el punto 4). La Venta deja de contar en el esperado y el Ticket de corte muestra "Anuladas: 2 Ventas, Q150, Tickets C1-0042 y C1-0047".
16. **Devolución**: sale del **Turno abierto de la Caja donde se hace**, en su propia línea "Devoluciones" por método de pago. El efectivo devuelto se resta del esperado: esperado = Fondo inicial + efectivo de Ventas + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo − Devoluciones en efectivo. Si esa Caja no tiene Turno abierto, pide abrirlo, igual que al vender. Los cortes ya cerrados no se tocan.

**Documentos**

17. La Devolución imprime o comparte un **Ticket de devolución**, numerado en la serie de la Caja, con el número del Ticket original, las líneas devueltas, el monto, el método y el Saldo nuevo si hubo Fiado. Lleva la leyenda "Este documento no es una factura" y es traducible como el resto.
18. La Anulación no imprime nada nuevo: al reimprimir la Venta sale "ANULADA", y su número de Ticket no se vuelve a usar.

**Ventas facturadas (ticket 13)**

19. Al anular o devolver una Venta marcada "facturada", el POS avisa: "Esta Venta tiene FEL N.º X. Debes anularla (o emitir una nota de crédito si es parcial) en tu facturador". La Venta queda en "Para facturar" como pendiente "Anular FEL" o "Nota de crédito", que el Dueño marca hecho, con el mismo seguimiento de plazo.
20. Si la Venta iba en una Factura diaria ya marcada, el aviso dice que hay que corregir esa Factura diaria.
21. Cuando llegue la FEL (primer mapa después del MVP), estos pendientes se harán desde el POS.

**Reportes**

22. Una Venta anulada sale de todas las cifras (ventas, margen, "Para facturar" si no estaba facturada) y aparece en una lista "Anuladas".
23. Una Devolución resta en la **fecha en que ocurre**, no en la de la Venta, tanto en ventas como en margen (al Costo guardado). Cómo se ven estos reportes sigue en la fog de **Reportes**.

**Afecta a otros tickets**: permisos (12), con comentario. El corte de caja (10) queda complementado por los puntos 15 y 16.

## Comments

- Del ticket 04 (Qué funciona sin internet): anular una Venta pide conexión.
- Del ticket 08 (Reglas del Fiado): anular o devolver una Venta fiada resta lo fiado del Saldo con un movimiento visible (no se borra). Si el Saldo queda negativo, pasa a Saldo a favor, que solo se usa en la próxima compra al Fiado. Falta decidir aquí cómo se devuelve el efectivo de una Venta pagada en parte al Fiado y en parte de contado.
- Del ticket 09 (Reglas de inventario): cada línea vendida guarda el Costo del momento y el historial del Producto muestra anulaciones. Falta decidir aquí si la devolución que regresa a Existencias entra al Costo guardado en la Venta (sin tocar el Costo promedio) y, si va a merma, si se registra como Ajuste con motivo Merma o vencido.
- Del ticket 10 (Corte de caja): el corte es por Caja y por Turno, y cuadra el efectivo a ciegas: esperado = Fondo inicial + efectivo de Ventas + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo. Falta decidir aquí cómo entra al corte el dinero devuelto por una anulación o devolución (¿en qué Turno, el de la Venta o el actual?) y cómo se muestra en el Ticket de corte.
