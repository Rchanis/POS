# 46: Importación de catálogo

**What to build:** El Dueño importa su catálogo desde .xlsx o .csv con una fila por forma de venta, con vista previa obligatoria.

**Blocked by:** 12 (Presentaciones, Unidad de almacén y Unidades propias), 16 (Categorías y Diseños de caja)

**Status:** ready-for-agent

- [ ] Plantilla descargable con encabezados y tres filas de ejemplo (tubo, clavo, refresco)
- [ ] Vista previa que marca filas con error e importa solo las buenas; archivo descargable con las filas con error y su motivo
- [ ] Los que ya existen (por código o nombre exacto) salen "ya existe" y se elige actualizar o saltar para todos
- [ ] Nunca cambia Existencias de un Producto que ya existe
- [ ] Reconoce abreviaturas comunes ("pza", "mts", "lb.") y pregunta una sola vez por cada palabra desconocida
- [ ] Crea las categorías que no existen
- [ ] Aguanta miles de filas
- [ ] Solo el Dueño, con conexión
