# 28: Estado de cuenta y pantalla Fiados

**What to build:** El Dueño ve el Estado de cuenta de un Cliente y lo envía por WhatsApp como texto. La pantalla "Fiados" lista los Clientes con Saldo para saber a quién cobrar.

**Blocked by:** 27 (Abonos y Saldo a favor)

**Status:** ready-for-agent

- [ ] Estado de cuenta con Fiados, Abonos, anulaciones y devoluciones en orden y el Saldo después de cada uno
- [ ] "Enviar estado de cuenta" comparte texto desde la última vez que el Saldo quedó en cero (máximo 90 días, o Saldo y últimos 10 movimientos si es largo)
- [ ] "Fiados" ordena por Saldo, muestra días desde el último Abono y marca a los que pasaron su Límite
- [ ] No se borra un Cliente con Saldo distinto de cero; con Saldo cero se desactiva conservando su historial
