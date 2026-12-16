# 29: Anulación de Venta

**What to build:** El Cajero busca una Venta (escaneando el Ticket, por número, por Cliente o en Ventas recientes) y el Dueño autoriza la Anulación con su PIN. Se anula la Venta entera, solo mientras su Turno siga abierto, con conexión y con motivo. Todo regresa a Existencias.

**Blocked by:** 09 (Datos fiscales y Ticket compartido), 18 (Existencias y Entradas con Costo promedio), 21 (Autorización del Dueño: cambiar precio y descuento)

**Status:** ready-for-agent

- [ ] Buscar la Venta por escaneo, número, Cliente o recientes
- [ ] Pide Autorización del Dueño y motivo; queda quién pidió y quién autorizó
- [ ] Solo con el Turno de la Venta abierto, con conexión y si la Venta ya subió
- [ ] Todo regresa a Existencias al Costo guardado
- [ ] La Venta queda "anulada", no se borra, sale "ANULADA" al reimprimir y su número no se reutiliza
- [ ] Las Ventas anuladas no cuentan en el esperado del corte
