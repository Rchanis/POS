# 11: Varios métodos de pago y Comprobante

**What to build:** El Negocio arranca con Efectivo, Tarjeta y Transferencia encendidos (el Fiado llega en el ticket 25). El Cajero cobra una Venta con uno o varios métodos y ve el vuelto en efectivo. El Dueño puede pedir Comprobante de pago (foto o referencia) por método; se captura también sin conexión.

**Blocked by:** 08 (Corte de caja a ciegas)

**Status:** ready-for-agent

- [ ] Una Venta se paga con varios métodos combinados; el vuelto sale solo del efectivo
- [ ] El Dueño enciende y apaga métodos y decide cuáles piden Comprobante
- [ ] El Comprobante se captura sin conexión y sube con la Venta
- [ ] Si la foto se pierde antes de subir, la Venta queda marcada "comprobante pendiente"
- [ ] El corte muestra los totales de cada método con su número de operaciones y señala las Ventas con comprobante pendiente
