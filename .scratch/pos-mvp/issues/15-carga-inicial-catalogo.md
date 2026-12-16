# Carga inicial del catálogo

Type: grilling
Status: resolved
Blocked by:

## Question

Una ferretería puede tener miles de Productos. ¿Cómo carga el Negocio su catálogo al empezar? Opciones: importar desde Excel o CSV (con qué columnas y cómo se expresan Unidad base, Presentaciones y Equivalencias), plantillas por giro, alta rápida escaneando códigos de barras, o solo el asistente del ticket 03. Definir también qué pasa con errores y duplicados en una importación, si se importan Existencias iniciales y Costo, y si se puede exportar el catálogo.

## Comments

- Del ticket 02: Unidad base fija por Producto; Presentaciones con Equivalencia, precio y código propio; hasta 3 decimales.
- Del ticket 03: solo nombre, Unidad base y precio son obligatorios; Costo y Existencias iniciales opcionales.
- Del ticket 06: app nativa en Android y Windows; importar un archivo es más cómodo en la compu.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 02 (Unidad base, Presentaciones, Equivalencia), ticket 03 (asistente y campos obligatorios), ticket 06 (Android y Windows), ticket 09 (Entradas y Costo promedio) y ticket 12 (Autorización del Dueño). Términos nuevos en `CONTEXT.md`: Importación de catálogo y Alta rápida.

**Formas de cargar el catálogo**

1. Tres formas en el MVP: **Importación de catálogo** desde una planilla, **Alta rápida** escaneando el código de barras y el asistente del ticket 03. Sin plantillas por giro: sin los precios y códigos propios del Negocio ahorran poco y mantenerlas cuesta.

**Importación de catálogo**

2. **Archivo**: se aceptan .xlsx y .csv. La pantalla de importar ofrece una plantilla con los encabezados y tres filas de ejemplo: tubo por metro con su pieza de 6 m, clavo por libra con su caja de 50 lb, refresco por pieza con su fardo de 12. Se puede importar en cualquier momento, no solo al empezar.
3. **Una fila por forma de venta**: las filas con el mismo nombre de Producto se juntan en un Producto; la fila sin Equivalencia es la Unidad base y las demás son Presentaciones, cada una con su precio y su código de barras. Un Producto sin Presentaciones es una sola fila.
4. **Columnas**: obligatorias nombre, Unidad (de medida) y precio. Opcionales: código de barras, categoría, Equivalencia (solo en filas de Presentación), Costo, Existencias iniciales, Mínimo y "Lleva Existencias" (sí/no). Costo y Existencias se escriben siempre en Unidad base. Una categoría que no existe se crea sola. La Unidad de almacén, la foto y "Precio al vender" no van en la planilla; se completan en la pantalla del Producto.
5. **Existencias iniciales**: las de un Producto nuevo se registran como una Entrada inicial con su Costo, igual que en el asistente del ticket 03.
6. **Quién y dónde**: solo el Dueño, con conexión, en cualquier dispositivo (también en "Solo administrar"). La pantalla avisa que es más cómodo en la compu, sin bloquear en Android.
7. **Vista previa obligatoria**: nada se guarda hasta que el Dueño confirma. La vista previa marca las filas con error (precio vacío, unidad desconocida sin asignar, Equivalencia en la fila base, dos filas iguales en el mismo archivo). Se importan las filas buenas y se descarga un archivo con las filas con error y su motivo, para corregirlas y subirlas de nuevo.
8. **Productos que ya existen**: se reconocen por código de barras y, si no tienen, por nombre exacto. En la vista previa salen como "ya existe" y el Dueño elige para todos: actualizar sus datos (precio, categoría, Presentaciones, Costo, Mínimo) o saltarlos. Las Existencias de un Producto que ya existe nunca cambian por importación; para eso están la Entrada, el Ajuste y el Conteo.
9. **Unidades escritas a mano**: se reconocen las abreviaturas comunes de las unidades predefinidas ("pza", "mts", "lb."). Las que no se reconocen salen en la vista previa para que el Dueño las asigne a una unidad existente o las cree como unidad propia (con o sin decimales), una sola vez por palabra.
10. **Sin deshacer**: no hay botón para deshacer una importación confirmada. Un error se corrige volviendo a importar con "actualizar", o con Ajustes para las Existencias.

**Exportar**

11. El Dueño descarga el catálogo en el mismo formato de la planilla, con Costo y Existencias actuales: sirve de respaldo, para revisarlo en Excel y para cambiar precios en bloque y volver a importarlo con "actualizar".

**Alta rápida**

12. Se escanea un código desconocido y se piden solo nombre, precio y Unidad base (sugerida por el nombre, como en el ticket 03). Lo demás se completa después en la pantalla de frases. Funciona también sin conexión.
13. Los Productos creados por Alta rápida, y en general los que no tienen Costo o Existencias, quedan en la lista **"Por completar"** del Dueño.
14. **Código desconocido al vender**: el Dueño con su sesión puede hacer el Alta rápida desde la Venta. Para el Cajero depende de un ajuste del Negocio, **"Alta rápida al vender"**, que decide el Dueño y viene apagado: apagado, el Cajero solo ve "código no registrado" y busca el Producto por nombre; encendido, el Cajero hace el Alta rápida con Autorización del Dueño. Esto se suma a las acciones con Autorización del ticket 12.
