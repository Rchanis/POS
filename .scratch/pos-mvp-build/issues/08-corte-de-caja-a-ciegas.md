# 08: Corte de caja a ciegas

**What to build:** El Cajero registra Entradas y Salidas de efectivo con monto y motivo, y hace el Corte de caja contando el efectivo a ciegas: escribe un solo total y al guardar ve "Cuadra", "Faltante Q12.50" o "Sobrante Q5". Indica cuánto se queda en la Caja, que se propone como Fondo inicial del siguiente Turno. Todo funciona sin conexión y el corte sube por la cola.

**Blocked by:** 05 (Primera Venta de contado en la Caja)

**Status:** ready-for-agent

- [ ] Entradas y Salidas de efectivo con monto y motivo libre, dentro del Turno abierto
- [ ] Esperado = Fondo inicial + efectivo de Ventas (neto del vuelto) + Entradas − Salidas (Abonos y Devoluciones se suman en sus tickets)
- [ ] El conteo es de un solo total y no muestra el esperado antes de guardar
- [ ] La diferencia se guarda y no bloquea
- [ ] Lo que se queda se propone como Fondo inicial del siguiente Turno; si el Fondo abierto no coincide, se anota la diferencia
- [ ] El corte no se puede editar
- [ ] Abrir y cortar el Turno funciona sin conexión, y la apertura, los movimientos y el corte suben por la cola
