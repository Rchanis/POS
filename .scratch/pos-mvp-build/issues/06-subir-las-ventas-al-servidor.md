# 06: Subir las Ventas al servidor

**What to build:** La Caja sube cada Venta por la cola de sincronización apenas hay internet, sin que nadie haga nada. El endpoint de subida recibe lotes, es idempotente por UUID y responde qué aceptó y qué avisos generó. El servidor guarda la Venta tal cual, sin recalcular precios, y el Dueño la ve en una lista simple de Ventas.

**Blocked by:** 05 (Primera Venta de contado en la Caja)

**Status:** ready-for-agent

- [ ] Cada Venta sube sola apenas hay conexión, en orden
- [ ] Subir el mismo lote dos veces no duplica Ventas
- [ ] El servidor nunca recalcula el precio cobrado
- [ ] La respuesta dice qué operaciones aceptó y qué avisos generó
- [ ] El Dueño ve las Ventas subidas con número, fecha y total
- [ ] La subida de la cola está probada por la API contra las dos versiones de la capa de repositorios
