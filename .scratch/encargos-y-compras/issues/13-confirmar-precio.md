# 13: Confirmar precio con el Proveedor

**What to build:** Desde el código, el Dueño abre la página del Proveedor, lee el precio de hoy y lo guarda para comparar.

**Blocked by:** 09 (Revisión de precios), 12 (Código del proveedor)

**Status:** done

- [x] El Proveedor tiene una dirección de búsqueda opcional con {codigo}; solo acepta https y escapa el código
- [x] Para PriceSmart Guatemala se propone la dirección probada que está en el spec, y se puede cambiar
- [x] Sin dirección, el código solo se muestra y se copia
- [x] La persona escribe el precio que vio y queda la fecha en que se confirmó; no se consulta la página automáticamente
- [x] El aviso de cambio compara contra el precio confirmado, si lo hay
- [x] Confirmar no cambia el Costo ni el último precio pagado
- [x] Al registrar un precio pagado en ese Proveedor, la confirmación anterior deja de usarse
