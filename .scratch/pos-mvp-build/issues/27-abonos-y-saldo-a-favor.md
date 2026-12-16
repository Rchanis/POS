# 27: Abonos y Saldo a favor

**What to build:** Un botón "Abono" en la caja y en la ficha del Cliente registra monto y método. Sale un Ticket de Abono en la serie de la Caja. Con conexión no se acepta un Abono mayor que el Saldo; un Saldo negativo es Saldo a favor y se usa en la próxima compra al Fiado. El corte separa "Abonos de Fiado" y "Vendido al Fiado".

**Blocked by:** 08 (Corte de caja a ciegas), 25 (Venta al Fiado)

**Status:** ready-for-agent

- [ ] Abono con monto y método, dentro del Turno abierto, también sin conexión
- [ ] Con conexión no se acepta un Abono mayor que el Saldo
- [ ] Ticket de Abono con Saldo anterior, monto y Saldo nuevo, numerado en la serie de la Caja
- [ ] Un Saldo negativo se muestra como Saldo a favor y se usa en el siguiente Fiado
- [ ] Escenario de punta a punta: un Abono sin conexión deja Saldo a favor al sincronizar
- [ ] El esperado del corte suma los Abonos en efectivo; el corte muestra "Abonos de Fiado" y "Vendido al Fiado" sin sumar lo fiado al dinero
