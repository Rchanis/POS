# 07: Vender sin conexión

**What to build:** Con la API "sin conexión" la Caja sigue vendiendo sin límite de tiempo. Lo pendiente sube solo cuando vuelve la conexión. A las 24 horas sin sincronizar aparece "tienes X Ventas pendientes de subir". Lo que pide conexión lo dice claro.

**Blocked by:** 06 (Subir las Ventas al servidor)

**Status:** ready-for-agent

- [ ] Sin conexión se vende y cada Venta queda en la cola
- [ ] Al volver la conexión la cola sube sola y queda vacía
- [ ] Si la subida falla a medias, reintentar no duplica (escenario de punta a punta del spec)
- [ ] A las 24 h sin sincronizar se ve el aviso con el número de Ventas pendientes (parámetro)
- [ ] Las acciones que piden conexión muestran que necesitan internet en vez de fallar en silencio
- [ ] Dos Cajas que venden las últimas Existencias sin conexión: las dos Ventas valen (cuando exista el inventario, ver ticket 18)
