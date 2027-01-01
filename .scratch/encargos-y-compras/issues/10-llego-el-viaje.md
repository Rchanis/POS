# 10: Llegó, el Viaje completo

**What to build:** Al volver a Salamá, el Dueño toca "Llegó" una vez: lo de los Clientes queda apartado y lo demás entra a Existencias.

**Blocked by:** 04 (Llegó, cosa por cosa), 08 (Lista de compras por Proveedor), MVP 33 (Entradas completas)

**Status:** ready-for-agent

- [ ] Crea una Entrada con lo que va a Existencias y su Costo, y actualiza el último precio de cada Proveedor
- [ ] Lo de Encargos queda apartado y guarda su propio Costo
- [ ] Lo de un Encargo cancelado en el camino entra a Existencias
- [ ] Lo que no tiene precio queda en "Entradas sin costo" y se puede completar después
- [ ] Cierra el Viaje y abre el siguiente
- [ ] Pide conexión, y tocarlo dos veces no duplica la Entrada

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
