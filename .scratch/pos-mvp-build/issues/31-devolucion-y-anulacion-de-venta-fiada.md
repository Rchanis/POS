# 31: Devolución y Anulación de Venta fiada

**What to build:** Anular o devolver una Venta que tuvo Fiado resta primero lo fiado del Saldo con un movimiento visible; lo que sobra se devuelve por el mismo método o queda como Saldo a favor si el Cliente puede fiar.

**Blocked by:** 27 (Abonos y Saldo a favor), 30 (Devolución)

**Status:** ready-for-agent

- [ ] Lo devuelto o anulado resta primero lo fiado del Saldo
- [ ] Lo que sobra sale por el mismo método o en efectivo, o queda como Saldo a favor si el Cliente tiene "Puede fiar"
- [ ] El Ticket de devolución muestra el Saldo nuevo
- [ ] El movimiento aparece en el Estado de cuenta
- [ ] Escenario de punta a punta: Devolución de una Venta mixta (efectivo y Fiado) resta primero lo fiado y cuadra el corte del Turno actual
