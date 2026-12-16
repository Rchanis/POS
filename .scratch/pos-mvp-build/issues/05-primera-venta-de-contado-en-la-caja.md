# 05: Primera Venta de contado en la Caja

**What to build:** En la Caja: el primer intento de vender sin Turno pide solo el Fondo inicial (puede ser Q0) y abre el Turno. El Cajero agrega Productos por pieza tocándolos, ve la Venta en curso con su total, cobra en efectivo y ve el vuelto. La Venta queda guardada en la Caja con el número C1-0001 y todo lo que el spec pide guardar. Todo pasa en el motor de la Caja, debajo de la pantalla.

**Blocked by:** 02 (Medidas y Precio e impuestos), 04 (Registrar Caja y bajar el catálogo)

**Status:** ready-for-agent

- [ ] Vender sin Turno pide el Fondo inicial, abre el Turno y sigue con la Venta
- [ ] A lo más un Turno abierto por Caja
- [ ] Tocar un Producto por pieza agrega 1; se puede cambiar la Cantidad, quitar la línea o vaciar la Venta en curso
- [ ] Cobrar en efectivo muestra el vuelto
- [ ] La Venta guarda UUID del dispositivo, fecha y hora -06:00, GTQ, copia del Régimen, Caja, Turno, Usuario, número de Ticket, líneas con precio de lista, cobrado, total, gravable e IVA, pagos y estado, y reserva los campos FEL
- [ ] Las Ventas se numeran en la serie de la Caja (C1-0001, C1-0002…) y un número nunca se reutiliza
- [ ] Probado por la interfaz del motor de la Caja
