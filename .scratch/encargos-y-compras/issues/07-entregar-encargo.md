# 07: Entregar y cobrar

**What to build:** El Usuario entrega todo o parte de un Encargo; se usa el Anticipo, se cobra el resto y nace la Venta.

**Blocked by:** 02 (Anticipos y su lugar en el Corte de caja), 06 (Llegó: apartar y dar entrada), MVP 25 (Venta al Fiado)

**Status:** ready-for-agent

- [ ] Entrega parcial: lo demás sigue abierto
- [ ] El Anticipo se usa primero y una sola vez entre varias entregas
- [ ] El resto se paga con cualquier método, y con Fiado solo si el Cliente "Puede fiar"
- [ ] La Venta sale por el total entregado y el corte no suma otra vez el Anticipo
- [ ] Si sobra Anticipo al cerrar, indica cuánto devolver
- [ ] Escenario: Anticipo Q1,470, entrega Q3,240, cobra Q1,770

Los números con "MVP" son tickets de `.scratch/pos-mvp-build/issues/`.
