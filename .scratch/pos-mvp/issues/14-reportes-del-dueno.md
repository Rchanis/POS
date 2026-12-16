# Reportes del Dueño

Type: grilling
Status: resolved
Blocked by:

## Question

¿Qué reportes necesita el Dueño en el MVP y desde dónde los ve? Candidatos: ventas del día y por periodo, Productos más vendidos, Costo y margen, existencias bajas, Saldos de Fiado, cortes de caja con sus diferencias por Cajero o por día, Ventas anuladas y Devoluciones. Definir cuáles entran, qué filtros llevan (fechas, Caja, Cajero, método de pago), si se pueden exportar (Excel, PDF, WhatsApp), si piden conexión y si el Cajero ve alguno.

## Comments

- Del ticket 04: lo que no es vender, recibir Abonos o entregar el Ticket pide conexión.
- Del ticket 09: el Cajero nunca ve el Costo ni el margen.
- Del ticket 10: cada corte guarda faltante o sobrante; el Dueño puede agregar notas.
- Del ticket 12: existe el dispositivo "Solo administrar", que no es Caja.
- Del ticket 13: la pantalla "Para facturar" ya existe y no es un reporte nuevo.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (lo que no es vender pide conexión), ticket 08 (pantalla "Fiados"), ticket 09 (Costo guardado en cada Venta; el Cajero no ve Costo ni margen; alerta de Existencias bajas), ticket 10 (Corte de caja y Ticket de corte), ticket 11 (Anulaciones y Devoluciones), ticket 12 (el Cajero no ve reportes; dispositivo "Solo administrar"; Autorización del Dueño) y ticket 13 ("Para facturar" ya existe). Términos nuevos en `CONTEXT.md`: Resumen de ventas, Ventas netas, Ganancia y Resumen diario.

**Qué reportes entran**

1. **Cinco reportes**: Resumen de ventas, Productos más vendidos, Ganancia, Cortes de caja, y Anulaciones y Devoluciones.
2. **Se enlazan, no se duplican**: la alerta de Existencias bajas (ticket 09), la pantalla "Fiados" con los Saldos (ticket 08) y "Para facturar" (ticket 13) se abren desde Reportes.
3. **Autorizaciones del Dueño**: sin reporte propio. Se ven dentro de Anulaciones y Devoluciones (quién pidió, quién autorizó) y como dato en las líneas con precio cambiado.

**Dónde y cuándo**

4. Pantalla **"Reportes"**, solo con sesión de Dueño, en cualquier dispositivo (Caja o "Solo administrar"). Pensada primero para celular: cifras grandes arriba, detalle abajo. El Cajero no ve ninguno (ticket 12).
5. **Piden conexión**, porque juntan las Ventas de todas las Cajas. Si una Caja tiene Ventas sin sincronizar, el reporte lo avisa ("Caja 2 sin sincronizar desde las 3:10 p. m.").

**Periodos, filtros y cálculo**

6. **Periodos**: Hoy, Ayer, Esta semana, Este mes, Mes pasado y rango de fechas. **Filtros**: Caja y Cajero. El método de pago es un desglose dentro del Resumen, no un filtro.
7. **Una Venta pertenece al día de su fecha y hora**, aunque su Turno haya pasado de medianoche. Los Cortes de caja se listan por Turno.
8. **La Venta anulada no cuenta** en las cifras; se lista aparte con su número. **La Devolución resta en la fecha en que se hizo**, no en la de la Venta original, para que un periodo ya cerrado no cambie.

**Resumen de ventas**

9. Muestra Ventas, Devoluciones y **Ventas netas**, número de Ventas y el desglose por método de pago.
10. **El Fiado es un método de pago más** en el desglose ("Fiado Q300") y cuenta en Ventas netas. Los **Abonos** van en un bloque aparte, "Cobrado de Fiados", que no suma a las ventas. El Resumen responde cuánto se vendió y cuánto dinero entró.

**Productos más vendidos**

11. Ordenados por monto vendido por defecto, con opción de ordenar por Ganancia. Cada fila muestra la Cantidad en Unidad base, y en Unidad de almacén si el Producto la tiene ("3 cajas y 12 lb"). Lo vendido por Presentación suma a su Producto.

**Ganancia**

12. **Ganancia = Ventas netas menos el Costo guardado en cada línea** (ticket 09), con las Devoluciones restando su Costo también. Las líneas sin Costo (Productos que nunca lo tuvieron) no entran: el reporte muestra aparte "Q1,250 vendidos sin Costo" con enlace a esos Productos, para no inflar el margen.

**Cortes de caja**

13. Lista de Cortes del periodo con Caja, Cajero, fecha, efectivo esperado, contado, faltante o sobrante y la nota del Dueño. Arriba, el total de faltantes y sobrantes **por Cajero**. Al tocar un Corte se abre su Ticket de corte. Las Entradas y Salidas de efectivo se ven dentro de cada Corte, sin reporte propio.

**Exportar**

14. Cada reporte se descarga en **Excel** (para el contador). El Resumen de ventas se comparte por **WhatsApp como texto**, igual que el Estado de cuenta. Sin PDF en el MVP.

**Resumen diario** (pedido por Raul en esta conversación)

15. **Notificación de la app** a cada Dueño, a una hora fija que cada uno elige (9:00 p. m. por defecto), encendida por defecto y apagable por cada Dueño. Los Cajeros nunca la reciben.
16. **Dice en pocas líneas**: Ventas netas y número de Ventas, Ganancia, faltante o sobrante de los Cortes del día, cuántas Anulaciones y Devoluciones hubo y cuántos Productos están en Existencias bajas. Si hay un Turno abierto a esa hora, lo dice ("Caja 1 sigue abierta") y cuenta lo vendido hasta ese momento.
17. Al tocarla abre el Resumen de ventas de ese día. **WhatsApp automático fuera del MVP** (la API de WhatsApp Business cobra por mensaje y pide aprobar plantillas); el Dueño comparte el Resumen a mano.

**Fuera del MVP**

18. Ventas por hora o por día de la semana, PDF de reportes y resumen por WhatsApp automático.

**Afecta a otros tickets**: confirma el punto 15 del ticket 12 (el Cajero no ve reportes) y el punto 7 (reportes solo con sesión de Dueño). El Resumen diario necesita notificaciones de la app (ticket 06, app nativa).
