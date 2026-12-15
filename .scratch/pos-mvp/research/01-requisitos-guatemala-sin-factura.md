# Investigación: qué exige Guatemala para vender sin Factura y qué guardar para emitir FEL después

Ticket: `.scratch/pos-mvp/issues/01-requisitos-guatemala-sin-factura.md`
Fecha: 2026-12-15

> **Aviso de método.** La red de esta sesión no permitió abrir `portal.sat.gob.gt`, el texto de la Ley del IVA (copias en tse.org.gt, icnl.org), vlex, Deloitte ni Consortium Legal. Lo que sí se leyó **directamente de fuente primaria** es el repositorio oficial de la SAT con los esquemas XSD y catálogos del Régimen FEL (`github.com/fel-sat-gob-gt/cat`, ramas `master` y `desa`, “mantenido por la Gerencia de Informática de la SAT”). Lo demás (texto de la ley, reglamento, acuerdos) se reconstruyó con búsquedas web que citan esas normas; cada afirmación lleva su nivel de confianza: **[P]** = verificado en fuente primaria, **[S]** = fuentes secundarias coincidentes, **[?]** = dudoso o contradictorio. Ver la lista de incertidumbres al final. **Antes de lanzar, un contador guatemalteco debe validar las secciones 1 y 2.**

---

## 0. Respuesta corta

1. **En Guatemala no existe la “venta sin factura” legal para un contribuyente.** La Ley del IVA (Decreto 27-92, art. 29) obliga a emitir y entregar factura en *todas* las ventas, incluidas las exentas, y al comprador a exigirla [S]. Hoy esa factura solo puede ser un DTE certificado (FEL). Un Ticket no fiscal **no sustituye** la Factura; no emitirla es una infracción sancionada con cierre temporal del establecimiento (Código Tributario arts. 85-86, de 10 a 20 días) [S].
2. **La excepción importante es el Pequeño Contribuyente:** puede juntar las ventas **menores de Q50** del día en **una sola factura al final del día** (Ley del IVA art. 49), salvo que el cliente pida su factura [S]. Para el régimen general no hay consolidación diaria: se factura al momento de la venta [S].
3. **Consecuencia de producto:** el MVP no puede prometer que “vender sin factura” es legal. Lo honesto es: *el MVP registra la Venta y emite un Ticket no fiscal; el Negocio sigue obligado a emitir su FEL* (hoy, por ejemplo, con la herramienta gratuita de la SAT o con su certificador). El MVP sí puede ayudar mucho: (a) imprimir en el Ticket “Este documento no es una factura”; (b) dar al Dueño el **resumen diario de ventas menores de Q50** para la factura consolidada del Pequeño Contribuyente; (c) guardar cada Venta con todos los datos que pide un DTE para certificarla después con el complemento FEL.
4. **Certificar “después” tiene un límite técnico corto.** La SAT avisa cuando la fecha de emisión del DTE tiene más de 3 días (el mensaje dice 5) respecto de la certificación, y no acepta una fecha de emisión de un mes distinto/posterior al de certificación [P]. Fuera de la contingencia (falla justificada, con Número de Acceso), certificar al final del día no es la regla sino la excepción. Para el diseño: el complemento FEL debe certificar **al momento o, como máximo, el mismo día**; diseñar para “cola offline que se vacía en horas”, no en semanas.
5. **Impuestos que el MVP debe aplicar:**
   - Régimen general (`GEN`): IVA 12 % **incluido en el precio** al público. Desglose por línea: `MontoGravable = Total / 1.12`, `MontoImpuesto = MontoGravable × 0.12` [P para la fórmula del DTE].
   - Pequeño Contribuyente (`PEQ`): **no se cobra ni se desglosa IVA** al cliente; el Negocio paga 5 % sobre sus ingresos brutos mensuales. Su documento es la `FPEQ`, sin nodo de impuestos y con la frase “No genera derecho a crédito fiscal” [P].
   - Consumidor Final (“CF”) solo hasta **menos de Q2,500** por documento; desde ahí hay que pedir NIT o CUI [S, ver incertidumbres].

---

## 1. Obligaciones fiscales al vender

### 1.1 Obligación de facturar

- **Ley del IVA, art. 29:** los contribuyentes deben emitir y entregar al adquirente, y este exigir y retirar, facturas por las ventas y servicios, incluso por operaciones exentas [S]. Fuentes: Prensa Libre, <https://www.prensalibre.com/?p=2048226>; texto de la ley (no abierto por la red): <https://www.tse.org.gt/images/UECFFPP/leyes/decreto_27-92-iva.pdf>.
- **El “CF” lo regula el reglamento, no la ley.** El Reglamento (Acuerdo Gubernativo 5-2013), art. 30, numeral 9, reformado por el **Acuerdo Gubernativo 245-2022** (publicado el 13-14 de octubre de 2022, vigente desde el 14-15 de enero de 2023): solo se pueden poner las palabras “Consumidor Final” o “CF” en documentos por ventas **menores de Q2,500**; en agua, luz y teléfono el tope es de Q500 [S]. Si el comprador no tiene NIT se puede usar el CUI del DPI [S]. Fuentes: Deloitte Tax Alert 22-13 <https://www.deloitte.com/content/dam/Deloitte/gt/Documents/tax/notas-fiscales/Tax%20Alert%2022-13.pdf>; Bloomberg Línea <https://www.bloomberglinea.com/2022/10/14/reformas-a-la-ley-del-iva-en-guatemala-cambios-claves-en-la-emision-de-facturas/>; La Hora <https://lahora.gt/lh-economia/andrea-solorzano/2022/10/14/reforman-reglamento-del-iva-con-monto-limite-para-consumidor-final/>; Consortium Legal <https://consortiumlegal.com/2022/11/08/guatemala-modificaciones-al-reglamento-del-impuesto-al-valor-agregado-se-pueden-emitir-facturas-cf/>. El Acuerdo Gubernativo 12-2023 volvió a tocar el artículo para los servicios básicos (EY <https://www.ey.com/es_ce/technical/tax/tax-alerts/guatemala-nuevas-reformas-a-los-requisitos-de-los-documentos-tributarios>).
- **El esquema FEL admite “CF” como receptor** [P]: `tipoNITReceptor` acepta un NIT, un CUI de 13 dígitos, `CF` o una identificación extranjera (`TipoEspecial` = `CUI` | `EXT`). Fuente: `xsd/GT_Documento-0.2.1.xsd` (rama `desa`) de <https://github.com/fel-sat-gob-gt/cat>.

### 1.2 ¿Cuándo se puede usar un Ticket no fiscal?

- **No encontré ninguna norma que autorice un “ticket no fiscal” en lugar de la factura**, ni un texto obligatorio para él. Todo lo que se encontró apunta a lo contrario: la obligación de facturar es por cada venta [S].
- **Sanción por no emitir factura:** Código Tributario (Decreto 6-91), arts. 85-86: cierre temporal del establecimiento de **10 a 20 días hábiles** continuos; para Pequeño Contribuyente puede sustituirse por multa (una fuente dice Q5,000) [S/?]. Fuentes: Prensa Libre “Termómetro fiscal” <https://www.prensalibre.com/?p=24829118>, <https://www.prensalibre.com/?p=5103751>; texto: <https://es.wikisource.org/wiki/C%C3%B3digo_Tributario_de_la_Rep%C3%BAblica_de_Guatemala_(Decreto_Ley_6-91)> (no abierto).
- **Uso legítimo del Ticket:** comprobante interno, para el cliente (detalle, Fiado, garantía, WhatsApp) **además** de la Factura, o como respaldo de las ventas menores de Q50 del Pequeño Contribuyente que se consolidan al final del día.
- **Recomendación (no es requisito legal encontrado):** que el Ticket diga de forma visible “**Este documento no es una factura**” o “Comprobante no fiscal” y que no imite el formato de un DTE (no mostrar “Factura”, ni “Serie/Número de autorización”, ni desglose de IVA que parezca un documento tributario). Así se evita confundir al cliente y que el Negocio parezca emitir documentos falsos.

### 1.3 Pequeño Contribuyente

- **Tarifa:** 5 % sobre los ingresos brutos totales del mes; las facturas **no** generan crédito fiscal al comprador [S]. Prensa Libre <https://www.prensalibre.com/economia/regimen-de-pequeno-contribuyente-en-guatemala-que-es-que-significa-ventajas-y-nuevo-limite-de-facturacion-en-2025/>; Deloitte Tax Alert 22-14 <https://www.deloitte.com/content/dam/Deloitte/gt/Documents/tax/notas-fiscales/Tax%20Alert%2022-14.pdf>.
- **Límite anual:** antes Q150,000; el **Decreto 31-2024** (vigente desde el 9 de abril de 2025) lo cambió a 125 salarios mínimos mensuales no agrícolas: **Q465,381.25 en 2025** y **Q500,285 en 2026**, según fuentes secundarias [S/?]. El mismo decreto eliminó el Régimen Electrónico de Pequeño Contribuyente (4 %). Fuentes: Prensa Libre (arriba); Vesco <https://vescco.tax/blog/regimen-pequeno-contribuyente-actualizado-2026/>; La Hora <https://lahora.gt/lh-economia/hloarca/2024/12/11/cambio-en-el-regimen-de-pequeno-contribuyente-aqui-lo-que-debe-saber/>.
- **Factura consolidada diaria (art. 49 Ley del IVA):** ventas **menores de Q50** pueden ir en una sola factura al final del día; si el cliente pide factura, se le debe dar. Es exclusiva del Pequeño Contribuyente [S]. Fuentes: Prensa Libre <https://www.prensalibre.com/?p=13413098>, <https://www.prensalibre.com/opinion/columnasdiarias/limites-de-facturas-a-cf-y-la-excepcion/>; vLex <https://vlex.com/vid/guatemala-obligaciones-tributarias-pequeno-925635009>.
- **FEL obligatorio para Pequeño Contribuyente** desde 2023 (fechas por segmento) [S]. Deloitte Tax Alert 22-14 (arriba).
- **Documento FEL:** `FPEQ` (Factura Pequeño Contribuyente). La SAT rechaza `FACT`, `FCAM`, `NDEB`, `NCRE`, `RDON`, `RECI` para un emisor PEQ y rechaza `FPEQ` para un emisor que no lo es (reglas `FEL_RCP316`, `FEL_RCP317`) [P]. Debe llevar la frase tipo 3, escenario 1: “No genera derecho a crédito fiscal” [P]. Fuente: `json/CatalogoMensajes-Produccion.json` y `json/CatalogoFrases-0.2.0.json` del repositorio SAT.

### 1.4 ¿Los precios al público deben incluir IVA?

- **Sí, en el régimen general el IVA va incluido en el precio** al consumidor. Se atribuye al art. 10 de la Ley del IVA (Prensa Libre <https://www.prensalibre.com/opinion/columnasdiarias/quien-es-el-que-realmente-paga-el-iva/>) [S]. El reglamento pide en la factura el “precio total de la operación, con inclusión del impuesto cuando corresponda” [S].
- **El FEL lo confirma [P]:** la regla `FEL_RCP348` valida que el `Total` de cada línea = `Precio` − `Descuento` + otros impuestos sumables “**excepto el IVA por estar ya incluido**”. Es decir, en el DTE el precio de la línea ya lleva el IVA y el IVA se *desglosa*, no se *suma*.
- **No pude verificar** si la Ley de Protección al Consumidor (Decreto 06-2003) exige además que los precios exhibidos incluyan impuestos [?]. Texto: <https://www.wipo.int/wipolex/es/text/235834>.
- **Implicación para la configuración “si los precios incluyen IVA”** del mapa: para venta al público en Guatemala, lo normal y lo que espera el FEL es **precio con IVA incluido**. Recomiendo **no hacerlo configurable en el MVP**: siempre guardar precios con IVA incluido (o, en PEQ, precio final sin desglose). Si más adelante se quiere capturar precios “más IVA” (por ejemplo, una ferretería que cotiza a empresas), el sistema convierte a precio con IVA en el momento de guardar.

---

## 2. Emitir FEL después: plazos, contingencia y anulaciones

### 2.1 Emisión frente a certificación

- El DTE lleva `FechaHoraEmision` (la pone el emisor) y el certificador agrega `FechaHoraCertificacion` [P] (`GT_Documento-0.2.1.xsd`).
- Reglas del catálogo oficial de mensajes [P]:
  - `FEL_INF300`: “La casilla Fecha y hora de emisión tiene una antigüedad **mayor a tres días** con respecto a la casilla Fecha y hora de certificación.” (El texto del mensaje dice “excede los **cinco** días”: el catálogo se contradice.) El prefijo `INF` parece *informativo* (no `RCP` de rechazo), pero no está confirmado.
  - `FEL_INF301`: la fecha de emisión no puede ser posterior al último día del mes de la certificación.
  - El certificador debe entregar a la SAT dentro de las 24 horas siguientes a la certificación.
  - Fuente: `json/CatalogoMensajes-Produccion.json` (versión del 11/11/2019) en <https://github.com/fel-sat-gob-gt/cat>. **Es un catálogo de 2019-2020; puede haber cambiado.**
- **Contingencia:** si el emisor no puede certificar de inmediato por una causa justificada, emite el documento con un `NumeroAcceso` que él mismo genera (entre 100000000 y 999999999) y lo certifica después [P para el campo]. Acuerdo de Directorio SAT 13-2018 (régimen FEL) y la nueva **Resolución SAT-DSI-1793-2026** (vigente desde el 12 de noviembre de 2026) piden que la contingencia sea justificable (guardar pruebas de la falla) y remiten los plazos a la Documentación Técnica FEL [S]. Prensa Libre habla de 3 a 5 días para enviar el documento de contingencia; una presentación de la SAT de 2018 dice “inmediato o 24 horas en contingencia” [S/?]. Fuentes: Vesco <https://vescco.tax/blog/nueva-resolucion-fel-sat-2026-9-puntos-que-pueden-costarle-el-credito-fiscal/>; USAC <https://auditoria.usac.edu.gt/wp-content/uploads/2019/07/FEL-presentacion-publica-2018.pdf>; Portal SAT <https://portal.sat.gob.gt/portal/efactura/>.
- **Conclusión para el diseño:** la falta de internet es un caso de contingencia aceptable, pero el uso normal es certificar al momento. **Certificar “a final de día” todas las ventas no es un régimen permitido** (salvo la factura consolidada del PEQ por las menores de Q50). El complemento FEL deberá: certificar en línea cuando haya conexión; si no, generar `NumeroAcceso` y certificar en cuanto vuelva la conexión, idealmente en horas y nunca después de unos pocos días ni cruzando de mes.

### 2.2 Anulación

- **Plazo:** desde el 1 de septiembre de 2023, un DTE solo se anula **hasta el vencimiento de la declaración mensual del IVA** del período en que se emitió (en la práctica, hasta el último día del mes siguiente). Regla `FEL_ANU375` [P]; Portal SAT, preguntas frecuentes <https://portal.sat.gob.gt/portal/preguntas-frecuentes/cumplimiento-tributario/> [S]. Fuera de plazo existe una “anulación extemporánea” que la SAT debe aprobar [S]. Si el receptor tiene NIT, la SAT le avisa y tiene 72 horas para responder [S] (Prensa Libre <https://www.prensalibre.com/opinion/columnasdiarias/anulacion-de-documentos-tributarios-electronicos/>).
- **Datos de la anulación** (`GT_AnulacionDocumento-0.1.0.xsd`) [P]: `NumeroDocumentoAAnular` (UUID de autorización), `NITEmisor`, `IDReceptor`, `FechaEmisionDocumentoAnular`, `FechaHoraAnulacion`, `MotivoAnulacion`. La fecha de anulación no puede ser anterior a la de emisión.
- **Nota de crédito (`NCRE`)** para devoluciones o correcciones después del plazo [P] (`GT_Complemento_Referencia_Nota-0.1.0.xsd`): lleva `NumeroAutorizacionDocumentoOrigen`, `FechaEmisionDocumentoOrigen` y `MotivoAjuste`. El IVA de la nota no puede superar el del documento original (las reglas `RCP` para cada impuesto). La fecha del original “se utiliza para verificar que pasados los **2 meses** una Nota de Crédito no incluya el IVA” [P].
- **Pequeño Contribuyente y notas de crédito:** según el catálogo de 2019 (`FEL_RCP316`), un emisor PEQ **no puede** emitir `NCRE`. Para devolver, anula dentro del plazo [P, pero puede estar desactualizado].

---

## 3. Qué debe pedir un DTE (esquema GT_Documento 0.2.1) [P]

Fuente: `xsd/GT_Documento-0.2.1.xsd` y catálogos JSON de <https://github.com/fel-sat-gob-gt/cat> (rama `desa`, 2020). Una fuente comercial menciona en 2026 nuevos complementos (p. ej. `ReferenciaDTE`) y validaciones de combustibles (Decreto 22-2026); verificar la versión vigente con el certificador elegido.

| Bloque | Campo | Obligatorio | Notas |
|---|---|---|---|
| DatosGenerales | `Tipo` | sí | `FACT` (general), `FPEQ` (pequeño), `NCRE`, `NDEB`, `FESP`, … |
| | `FechaHoraEmision` | sí | `aaaa-mm-ddThh:mm:ss-06:00` |
| | `CodigoMoneda` | sí | `GTQ` |
| | `NumeroAcceso` | no | solo en contingencia, 100000000–999999999 |
| Emisor | `NITEmisor`, `NombreEmisor` (≤255), `NombreComercial` (≤255), `CodigoEstablecimiento` (≥1), `AfiliacionIVA` (`GEN`/`PEQ`/…) | sí | datos del Negocio y su establecimiento ante la SAT |
| | `DireccionEmisor` (Direccion ≤200, CodigoPostal, Municipio, Departamento, Pais) | sí | |
| | `CorreoEmisor` | no | |
| Receptor | `IDReceptor` (NIT, CUI, ext. o `CF`), `NombreReceptor` (≤255) | sí | `TipoEspecial` = `CUI` o `EXT` cuando no es NIT |
| | `DireccionReceptor`, `CorreoReceptor` | no | |
| Frases | `TipoFrase` + `CodigoEscenario` | según régimen | tipo 1 = ISR (p. ej. “Sujeto a pagos trimestrales ISR”); tipo 3 = PEQ “No genera derecho a crédito fiscal”; tipo 4 = exento (con escenario) |
| Item (máx. 9999) | `NumeroLinea`, `BienOServicio` (`B`/`S`), `Cantidad` (decimal, hasta 10 decimales), `Descripcion` (≤10000), `PrecioUnitario`, `Precio` (= PU × cantidad), `Total` | sí | |
| | `UnidadMedida` | no | **máximo 3 caracteres** |
| | `Descuento` | no | |
| | `Impuestos/Impuesto`: `NombreCorto` (`IVA`), `CodigoUnidadGravable` (1 = 12 %, 2 = tasa 0), `MontoGravable`, `MontoImpuesto` | en `FACT` sí; en `FPEQ` no se incluye | |
| Totales | `TotalImpuestos/TotalImpuesto` (`NombreCorto`, `TotalMontoImpuesto`), `GranTotal` | sí (impuestos solo si aplica) | |
| Complementos | p. ej. `ReferenciasNota` para `NCRE` | según tipo | |
| Certificación (la llena el certificador) | `NITCertificador`, `NombreCertificador`, `NumeroAutorizacion` (UUID) con `Serie` y `Numero`, `FechaHoraCertificacion` | — | lo que el POS debe guardar de vuelta |

Montos: decimal ≥ 0, hasta 10 decimales.

---

## 4. Resultado: reglas de impuestos del MVP

1. **Configuración del Negocio (una vez):** régimen del IVA = `GEN` (general, 12 %) o `PEQ` (pequeño contribuyente, 5 %). Es un dato del Negocio, no de cada Venta, pero **se copia en cada Venta** porque el Negocio puede cambiar de régimen (p. ej., al superar el límite anual).
2. **Precios:** siempre **con IVA incluido** (lo que paga el cliente). Sin opción “más IVA” en el MVP (ver 1.4).
3. **Régimen general:** por línea, `gravable = round(total / 1.12, 2)` e `iva = total − gravable` (o `round(gravable × 0.12, 2)`, según lo que acepte el certificador; ver incertidumbres). Guardar el desglose por línea y la suma total.
4. **Productos exentos o de tasa 0:** fuera del MVP salvo que un giro lo pida; dejar en el Producto un campo “categoría de impuesto” con valor por defecto `IVA 12 %`, para no migrar después.
5. **Pequeño Contribuyente:** no se calcula ni se muestra IVA en el Ticket. El MVP puede mostrarle al Dueño el **5 % estimado** sobre las ventas del mes, solo como informe.
6. **Consumidor Final:** permitido si el total es **menor de Q2,500**; desde Q2,500 la Venta debe llevar NIT o CUI y nombre del Cliente. Para que la Venta pueda certificarse después, aplicar esta regla **desde el MVP**.
7. **Resumen diario del PEQ:** el informe de corte de caja debe separar “ventas menores de Q50 sin factura pedida” (total consolidable) de las demás (ticket 10, Corte de caja).
8. **Ticket:** leyenda fija “Este documento no es una factura”. Sin desglose de IVA que parezca factura (o, si se muestra, rotulado “IVA incluido”).
9. **Anulación y devolución en el MVP:** marcar la Venta como anulada o enlazar una devolución con la Venta original, **sin borrar nunca** la Venta (ticket 11). Esto se traduce después en `Anulación` (dentro del mes siguiente) o `NCRE`.

## 5. Resultado: datos del modelo de Venta

**Negocio (emisor)** — se guarda una vez, pero se copia (snapshot) en la Venta al certificar:
`nit`, `nombre_emisor` (razón social), `nombre_comercial`, `codigo_establecimiento`, dirección (`direccion`, `codigo_postal`, `municipio`, `departamento`, `pais`=`GT`), `correo`, `regimen_iva` (`GEN`/`PEQ`), `frase_isr` (tipo 1 + escenario; p. ej. “Sujeto a pagos trimestrales ISR” o “retención definitiva”).

**Venta (cabecera)**
- `id` (UUID generado en el dispositivo, sirve para no duplicar al sincronizar sin internet)
- `numero_ticket` interno y correlativo por Negocio/dispositivo (no es la serie/número FEL)
- `fecha_hora` con zona `-06:00` (hora de Guatemala) → será `FechaHoraEmision`
- `moneda` = `GTQ`
- `regimen_iva` copiado del Negocio
- `usuario_id` (Cajero)
- Cliente: `cliente_id` (opcional), `receptor_id` (NIT, CUI, ext. o `CF`), `receptor_tipo` (`NIT`/`CUI`/`EXT`/`CF`), `receptor_nombre` (≤255; “Consumidor Final” si es CF), `receptor_direccion` y `receptor_correo` opcionales
- `total_impuestos` (IVA), `gran_total`, `descuento_total`
- Pagos (métodos de pago, Fiado): no van al DTE, pero se guardan aparte
- `estado`: `registrada` | `anulada`; `anulada_en`, `motivo_anulacion`, `anulada_por`
- `venta_origen_id` (para devoluciones / notas de crédito)
- **Campos reservados para FEL** (vacíos en el MVP): `fel_estado` (`sin_certificar` | `en_contingencia` | `certificada` | `anulada` | `rechazada`), `fel_tipo_dte` (`FACT`/`FPEQ`/`NCRE`), `fel_uuid_autorizacion`, `fel_serie`, `fel_numero`, `fel_fecha_certificacion`, `fel_nit_certificador`, `fel_numero_acceso`, `fel_xml` (o referencia al archivo), `fel_mensajes_error`

**Línea de Venta**
- `numero_linea` (desde 1)
- `producto_id` + **copia** de `descripcion` (el Producto puede cambiar de nombre después)
- `bien_o_servicio` (`B`/`S`; el Producto lo trae, por defecto `B`)
- `cantidad` (decimal; el FEL acepta hasta 10 decimales)
- `unidad_medida` + **código de máximo 3 caracteres** para el FEL (relevante para el ticket 02: “MT”, “LB”, “UN”, …)
- `precio_unitario` con IVA incluido
- `precio` = cantidad × precio_unitario
- `descuento`
- `total` = precio − descuento
- Impuesto (régimen general): `impuesto_codigo` (`IVA`), `unidad_gravable` (1 = 12 %), `monto_gravable`, `monto_impuesto`
- `costo_unitario` (para margen; no va al DTE)

---

## 6. Incertidumbres (validar con un contador o con la SAT)

1. **[Alta] ¿Se puede vender legalmente con solo un Ticket?** Todo indica que **no** (art. 29 Ley del IVA). No encontré una excepción para el régimen general. Esto choca con la premisa del MVP de “vender sin Factura”; hay que decidir el mensaje al cliente y quizá adelantar el complemento FEL. No pude leer el texto oficial de la ley (red bloqueada).
2. **[Alta] Plazo real para certificar después.** El catálogo oficial (2019) dice 3 días en la validación y 5 en el mensaje (`FEL_INF300`), con prefijo informativo; la prensa habla de 3 a 5 días de contingencia; una presentación de la SAT dice 24 horas. La Resolución SAT-DSI-1793-2026 (noviembre de 2026) no fija un plazo según un análisis secundario. Confirmar en la Documentación Técnica FEL vigente o con el certificador.
3. **[Alta] Consumidor Final.** Q2,500 según el Acuerdo 245-2022 (reformado por el 12-2023). Un sitio no oficial afirma que el Decreto 31-2024 eliminó el CF por completo; otros (incluido otro sitio con las reglas FEL de noviembre de 2026) dicen que sigue con el tope de Q2,500. Hay además una resolución de la Corte de Constitucionalidad sobre la armonización NIT-CUI. Confirmar.
4. **[Media] Límite del Pequeño Contribuyente** (Q465,381.25 en 2025 / Q500,285 en 2026) y la vigencia del Decreto 31-2024: solo fuentes secundarias.
5. **[Media] Pequeño Contribuyente y Notas de crédito:** el catálogo de 2019 rechaza `NCRE` para PEQ; puede haber cambiado.
6. **[Media] Redondeo del IVA.** El FEL valida que `MontoImpuesto` esté “bien calculado” (`FEL_RCP3xx`), pero no se vio la tolerancia. Definir el redondeo (por línea, 2 decimales) cuando se elija certificador.
7. **[Media] Versión del esquema.** Se leyó `GT_Documento-0.2.1` (2020) del repositorio oficial; en 2026 hay complementos nuevos y la Resolución SAT-DSI-1793-2026. Los campos base no deberían cambiar, pero hay que comparar con la versión que use el certificador.
8. **[Baja] Texto obligatorio del Ticket.** No encontré norma que lo regule; “Este documento no es una factura” es una recomendación de diseño.
9. **[Baja] Ley de Protección al Consumidor:** no se verificó si obliga a exhibir precios con impuestos incluidos.
10. **[Baja] Sanciones exactas** (cierre de 10 a 20 días; multa sustituta de Q5,000 para PEQ): fuentes secundarias.

## 7. Fuentes

Primarias, leídas:
- SAT Guatemala, repositorio oficial de esquemas y catálogos FEL: <https://github.com/fel-sat-gob-gt/cat> — `master` (commit d930373, 2020-08-28) y `desa` (commit 3bbd780, 2020-09-14): `xsd/GT_Documento-0.2.1.xsd`, `xsd/GT_AnulacionDocumento-0.1.0.xsd`, `xsd/GT_Complemento_Referencia_Nota-0.1.0.xsd`, `json/CatalogoFrases-0.2.0.json`, `json/catalogoUnidadesGravables-0.1.3.json`, `json/CatalogoMensajes-Produccion.json`.

Primarias, citadas pero no abiertas (bloqueadas por la red de la sesión: portal.sat.gob.gt, tse.org.gt, icnl.org, vlex, deloitte.com, consortiumlegal.com):
- Ley del IVA, Decreto 27-92: <https://www.tse.org.gt/images/UECFFPP/leyes/decreto_27-92-iva.pdf>
- Reglamento de la Ley del IVA, Acuerdo Gubernativo 5-2013: <https://cgab.org.gt/wp-content/uploads/2023/10/Reglamento-de-la-Ley-del-IVA-Acuerdo-Gubernativo-5-2013_3.pdf>
- Acuerdo de Directorio SAT 13-2018 (régimen FEL): <https://gt.vlex.com/vid/acuerdo-directorio-no-13-913599220>
- Portal SAT, FEL y preguntas frecuentes: <https://portal.sat.gob.gt/portal/efactura/>, <https://portal.sat.gob.gt/portal/preguntas-frecuentes/cumplimiento-tributario/>
- Código Tributario, Decreto 6-91: <https://es.wikisource.org/wiki/C%C3%B3digo_Tributario_de_la_Rep%C3%BAblica_de_Guatemala_(Decreto_Ley_6-91)>
- Ley de Protección al Consumidor, Decreto 06-2003: <https://www.wipo.int/wipolex/es/text/235834>

Secundarias (resúmenes de búsqueda; ver enlaces en el texto): Deloitte Guatemala (Tax Alerts 22-13, 22-14), EY, Bloomberg Línea, La Hora, Prensa Libre (“Termómetro fiscal” y notas económicas), Consortium Legal, Vesco Consultores, USAC (presentación FEL 2018), vLex.
