# 19: Cajeros con PIN y cambio de Usuario

**What to build:** El Dueño crea Cajeros solo con nombre y PIN, y pone su propio PIN de 4 dígitos. En la Caja, cada Usuario entra eligiendo su nombre y escribiendo su PIN; la primera vez en esa Caja pide internet y después no. "Cambiar Usuario" deja la Caja esperando PIN, y varios Usuarios trabajan en el mismo Turno.

**Blocked by:** 05 (Primera Venta de contado en la Caja)

**Status:** ready-for-agent

- [ ] El Dueño crea Cajeros con nombre y PIN
- [ ] El PIN es de 4 dígitos y único por Negocio
- [ ] El primer inicio de un Usuario en una Caja pide internet; los siguientes solo el PIN
- [ ] "Cambiar Usuario" siempre visible; la Venta registra quién la hizo
- [ ] Tras 5 intentos fallidos ese Usuario queda bloqueado 5 minutos en esa Caja
- [ ] Los PIN bajan a la Caja guardados de forma segura
- [ ] Cada Usuario cambia su propio PIN
