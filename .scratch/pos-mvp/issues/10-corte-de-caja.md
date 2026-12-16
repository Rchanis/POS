# Corte de caja

Type: grilling
Status: resolved
Blocked by: —

## Question

¿Qué es el cierre del día en el MVP? Definir: si existe apertura de caja con fondo inicial, si el corte es por Cajero o por Negocio, cómo se cuadra el efectivo esperado contra el contado (faltantes y sobrantes), cómo entran los Abonos de Fiado y los distintos métodos de pago, y qué queda impreso o guardado.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (la Caja numera sus Tickets y vende sin conexión; Comprobante de pago por método de pago), ticket 08 (Fiado como método de pago que no entra como dinero; Abonos con su método de pago y Ticket de Abono) y ticket 09 (conteos a ciegas). Términos nuevos en `CONTEXT.md`: Turno, Fondo inicial, Corte de caja, Ticket de corte, Entrada de efectivo, Salida de efectivo.

**Turno**

1. **Apertura**: se abre un Turno declarando el Fondo inicial (puede ser Q0). El Turno va de la apertura al Corte de caja.
2. **Por Caja**: un solo Turno abierto por Caja a la vez. El efectivo es de la gaveta, no de la persona: varios Cajeros pueden trabajar en el mismo Turno cambiándose con PIN. Cada Venta guarda quién la hizo y el corte muestra el desglose por Cajero como información. El "cierre del día" del Negocio es el reporte que suma los cortes de todas las Cajas.
3. **Sin Turno no se vende**: si no hay Turno abierto, el primer intento de vender pide la apertura (un solo campo, el Fondo inicial) y sigue con la Venta. Toda Venta, Abono y Entrada o Salida de efectivo pertenece a un Turno.
4. **Quién**: el Cajero abre y corta. El Dueño ve todos los cortes y sus diferencias.
5. **No es obligatorio cortar cada día** ni se corta solo. Si al abrir la app el Turno abierto es de un día anterior, avisa "Turno abierto desde ayer, ¿hacer el corte?" y deja seguir.
6. **Sin conexión**: se abre y se corta sin internet. El corte se calcula en la Caja con sus propias Ventas y sube después; el reporte del Negocio avisa si una Caja no ha subido su corte, como con las Ventas (ticket 04).

**Efectivo durante el Turno**

7. **Entrada de efectivo y Salida de efectivo**: monto y motivo libre (meter sencillo, retiro del Dueño, pagar al repartidor). Las registra el Cajero o el Dueño; el Dueño las ve en el corte. No son gastos contables en el MVP. No confundir con la Entrada de mercadería.

**Cuadre**

8. **Esperado** = Fondo inicial + efectivo de Ventas (neto del vuelto) + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo.
9. **A ciegas**: el Cajero cuenta y escribe solo el total del efectivo (sin denominaciones), sin ver el esperado. Al guardar ve el resultado: "Cuadra", "Faltante Q12.50" o "Sobrante Q5". La diferencia queda guardada y no bloquea el cierre.
10. **Otros métodos de pago**: no se cuentan. Se muestran sus totales con el número de operaciones, y se señalan las Ventas con "comprobante pendiente".
11. **Abonos**: entran en el método con que se pagaron, en su propia línea "Abonos de Fiado".
12. **Fiado**: aparece aparte como "Vendido al Fiado" y no suma al dinero recibido.
13. **Lo que se queda en la Caja**: después de contar, el corte pregunta "¿Cuánto se queda en la Caja?"; lo demás se registra como retiro del corte. Lo que se queda se propone como Fondo inicial del siguiente Turno, editable al abrir; si no coincide, se anota la diferencia.

**Lo que queda guardado e impreso**

14. **El corte no se edita**. El Dueño puede agregarle una nota ("aparecieron Q20 bajo la gaveta"), visible en el corte.
15. **Ticket de corte**, impreso o compartido (WhatsApp/PDF): Caja; apertura y cierre del Turno con fecha, hora y quién; Fondo inicial; totales por método de pago; Abonos de Fiado; Vendido al Fiado; Entradas y Salidas de efectivo; esperado, contado y diferencia; lo que se queda en la Caja; rango de números de Ticket del Turno (del primero al último). Sin Costo ni margen, porque el Cajero no los ve. Texto traducible como el resto del Ticket.

**Pendiente en otros tickets**

- Cómo se reflejan en el corte las anulaciones y devoluciones (y el dinero devuelto): ticket 11.
- El reporte de cortes y diferencias por Cajero o por día para el Dueño: fog de **Reportes** en el mapa.

## Comments

- Del ticket 04 (Qué funciona sin internet): existe la Caja (cada dispositivo donde se vende, con su propia serie de Tickets). Las Ventas pueden subir tarde, así que el corte debe considerar Cajas sin sincronizar. Se aceptan todos los métodos de pago sin conexión, y el Dueño puede exigir un Comprobante de pago por método de pago.
- Del ticket 08 (Reglas del Fiado): "Fiado" es un método de pago que se combina con otros; la parte fiada no entra como dinero recibido. Los Abonos sí entran, cada uno con su método de pago, y tienen su propio Ticket de Abono en la serie de la Caja.
