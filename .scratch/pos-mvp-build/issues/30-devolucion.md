# 30: Devolución

**What to build:** El Dueño (o el Cajero con su Autorización) registra una Devolución total o parcial, por línea y Cantidad. Decide por línea si regresa a Existencias o va a pérdida. El dinero sale por el mismo método o en efectivo, del Turno abierto de la Caja donde se hace. La parte de Fiado va en el ticket 31.

**Blocked by:** 11 (Varios métodos de pago y Comprobante), 29 (Anulación de Venta)

**Status:** ready-for-agent

- [ ] Por línea y Cantidad en la unidad vendida, hasta lo vendido menos lo ya devuelto
- [ ] Se valúa al precio cobrado proporcional
- [ ] Cada línea regresa a Existencias al Costo guardado (sin tocar el Costo promedio) o va a pérdida como Merma o vencido o Daño
- [ ] El dinero sale por el mismo método o en efectivo, en la línea "Devoluciones" del Turno abierto; los cortes cerrados no cambian
- [ ] El esperado del corte resta las Devoluciones en efectivo
- [ ] Ticket de devolución con el número del Ticket original, lo devuelto, el monto y el método
- [ ] Aviso si la Venta tiene más de 30 días (parámetro), sin bloquear
- [ ] Pide conexión y Autorización del Dueño
