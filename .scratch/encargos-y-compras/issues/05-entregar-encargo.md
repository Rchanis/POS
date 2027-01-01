# 05: Entregar y cobrar

**What to build:** El Usuario entrega todo o parte de un Encargo; se usa el Anticipo, se cobra el resto y nace la Venta.

**Blocked by:** 03 (Anticipos y su lugar en el Corte de caja), 04 (Llegó, cosa por cosa), MVP 25 (Venta al Fiado)

**Status:** ready-for-agent

- [ ] Entrega parcial: lo demás sigue abierto
- [ ] El Anticipo se usa primero y una sola vez entre varias entregas
- [ ] El resto se paga con cualquier método, y con Fiado solo si el Cliente "Puede fiar"
- [ ] La Venta sale por el total entregado, enlazada al Encargo, y el corte no suma otra vez el Anticipo
- [ ] Si sobra Anticipo al cerrar, indica cuánto devolver y lo resta del esperado
- [ ] Sin conexión solo se entrega lo que la Caja ya sabe que está apartado
- [ ] Escenario: Anticipo Q1,470, entrega Q3,240, cobra Q1,770
- [ ] Escenario: Anticipo en un Turno y entrega en otro, y los dos cortes cuadran

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
