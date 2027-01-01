# 10: Llegó, el Viaje completo

**What to build:** Al volver a Salamá, el Dueño toca "Llegó" una vez: lo de los Clientes queda apartado y lo demás entra a Existencias.

**Blocked by:** 04 (Llegó, cosa por cosa), 08 (Lista de compras por Proveedor), MVP 33 (Entradas completas)

**Status:** done

- [x] Crea una Entrada con lo que va a Existencias y su Costo, y actualiza el último precio de cada Proveedor
  - La Entrada lleva el id del Viaje. El último precio también se actualiza con lo comprado de un Producto para un Encargo.
- [x] Lo de Encargos queda apartado y guarda su propio Costo
  - El Cajero ve que llegó, nunca lo que costó.
- [x] Lo de un Encargo cancelado en el camino entra a Existencias
  - Si no era un Producto, se crea uno "por completar" con su nombre y el precio que se le dio al Cliente. Completarlo espera al MVP que edita Productos.
  - Cancelar es del ticket 06: aquí se probó con líneas ya canceladas en la base.
- [x] Lo que no tiene precio queda en "Entradas sin costo" y se puede completar después
  - Se completa aunque Compras esté apagada. El Costo promedio se corrige con las Existencias de ese momento, sin contar dos veces lo que ya entró; cuando haya Ventas, lo ya vendido no se recalcula.
- [x] Cierra el Viaje y abre el siguiente
  - Lo no comprado sigue pendiente sin marcas. Pasa lo agregado a mano, y el Proveedor elegido solo si no hay uno habitual.
  - Para el Historial (ticket 11), cada cosa guarda lo que llegó, a cuánto se vendía y con qué precio se comparó.
- [x] Pide conexión, y tocarlo dos veces no duplica la Entrada
  - El Dueño confirma lo que vio: si otro dispositivo lo cambió, se lo dice y no cierra nada.
  - Una compra hecha sin señal en un Viaje que otro ya cerró no se aplica sola: queda a la vista para marcarla de nuevo o descartarla.

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
