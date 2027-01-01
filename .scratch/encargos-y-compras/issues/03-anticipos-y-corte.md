# 03: Anticipos y su lugar en el Corte de caja

**What to build:** El Usuario recibe uno o varios Anticipos de un Encargo, con botón de 50 %, y el Corte de caja los suma al efectivo esperado sin contarlos como Venta.

**Blocked by:** 02 (Encargo de punta a punta), MVP 09 (Datos fiscales y Ticket compartido), MVP 11 (Varios métodos de pago y Comprobante)

**Status:** done

- [x] Anticipo de cualquier monto hasta lo que falta, con método y Comprobante de pago
  - Efectivo, Tarjeta y Transferencia; el Dueño decide para cuáles se pide Comprobante (referencia o foto). Falta MVP 11 para apagar métodos.
- [x] Pide Turno abierto y funciona sin conexión
  - Si dos Cajas sin conexión reciben más de lo que falta, los dos Anticipos quedan y lo de más se ve en el Encargo y en el inicio del Dueño.
- [x] Documento de Anticipo en la serie de la Caja, con el total, lo dejado y lo que falta
  - Se ve en pantalla con "Este documento no es una factura". Compartirlo es del MVP 09 e imprimirlo, del MVP 10.
- [x] El corte muestra "Anticipos" aparte y suma los de efectivo al esperado
  - El esperado es Fondo inicial + Anticipos en efectivo. Ventas, Entradas y Salidas de efectivo se suman en `Turno.esperado` con MVP 04, 05 y 11. En la Caja solo se ve el último Corte; el servidor los guarda todos.
- [x] El Dueño ve el total de Anticipos por entregar

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
